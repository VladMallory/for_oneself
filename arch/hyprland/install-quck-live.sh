#!/usr/bin/env bash
set -euo pipefail

# Ничего не доустанавливаем в live-окружении: git на ISO нет, а `pacman -Sy git`
# — это partial upgrade, который ломается на переходе openssl 3 -> 4
# ("installing openssl (4.x) breaks dependency 'libcrypto.so=3-64'").
# curl, tar и reflector на ISO уже есть.

# --- лучшие зеркала перед установкой ---
echo "=== Настройка зеркал pacman (reflector) ==="
reflector --country Russia --latest 10 --protocol https --sort rate \
    --save /etc/pacman.d/mirrorlist || echo "WARN: reflector не смог обновить зеркала"

# Репозиторий скачиваем архивом, потому что git в live-окружении отсутствует.
# Если у провайдера не работает IPv6, обычный curl может упасть на TLS;
# во втором случае принудительно идём по IPv4.
fetch() {
    curl -fsSL "$1" || curl -4 -fsSL "$1"
}

rm -rf /tmp/for_oneself /tmp/for_oneself-main
fetch https://codeload.github.com/VladMallory/for_oneself/tar.gz/refs/heads/main \
    | tar -xz -C /tmp
cd /tmp/for_oneself-main/arch/hyprland

# --- размер swap ---
DEFAULT_SWAP_GB=20
if [ -t 0 ]; then
    read -r -p "Сколько ГБ swap нужно? [$DEFAULT_SWAP_GB]: " SWAP_GB || true
fi
SWAP_GB="${SWAP_GB:-$DEFAULT_SWAP_GB}"
export SWAP_GB

# --- драйвер видеокарты ---
detect_gpu() {
    local vendor
    for vendor in /sys/class/drm/card*/device/vendor; do
        [ -r "$vendor" ] || continue
        case "$(cat "$vendor" 2>/dev/null)" in
            0x8086) echo intel; return ;;
            0x1002) echo amd; return ;;
            0x10de) echo nvidia; return ;;
        esac
    done
    echo all
}

GPU_DETECTED="$(detect_gpu)"
GPU_ANSWER=""
if [ -t 0 ]; then
    printf 'Какая у вас видеокарта? (Например amd, intel, nvidia) [%s]: ' "$GPU_DETECTED"
    read -r GPU_ANSWER || true
fi
GPU_ANSWER="${GPU_ANSWER,,}"

case "$GPU_ANSWER" in
    "")               GPU_KEY="$GPU_DETECTED" ;;
    intel)            GPU_KEY=intel ;;
    amd|ati)          GPU_KEY=amd ;;
    nvidia*)          GPU_KEY=nvidia ;;
    nouveau)          GPU_KEY=nouveau ;;
    vm|virtualbox|vbox) GPU_KEY=vm ;;
    all)              GPU_KEY=all ;;
    *)
        echo "WARN: неизвестная видеокарта '$GPU_ANSWER', использую $GPU_DETECTED"
        GPU_KEY="$GPU_DETECTED"
        ;;
esac
export GPU_KEY

# --- драйвер мыши Logitech MX Master 3S (logiops) ---
INSTALL_LOGIOPS=1
LOGI_ANSWER=""
if [ -t 0 ]; then
    printf 'Нужно ли настроить MX Master 3S? [Yes/no]: '
    read -r LOGI_ANSWER || true
fi
case "${LOGI_ANSWER,,}" in
    no|n|нет|0|false) INSTALL_LOGIOPS=0 ;;
    *)                INSTALL_LOGIOPS=1 ;;
esac
export INSTALL_LOGIOPS

# --- выбор диска ---
list_disks() {
    lsblk -d -b -o NAME,SIZE,TYPE,RM,TRAN,MODEL -J -p 2>/dev/null | python3 -c '
import json, sys
data = json.load(sys.stdin)
disks = [d for d in data["blockdevices"] if d.get("type") == "disk"]

def sort_key(d):
    usb = bool(d.get("rm")) or d.get("tran") == "usb"
    return (usb, 0 if "nvme" in d.get("name", "") else 1, d.get("name", ""))

for d in sorted(disks, key=sort_key):
    size = int(d.get("size") or 0)
    gib = size / 1024 ** 3
    human = f"{gib:.1f}G" if gib < 1024 else f"{gib / 1024:.2f}T"
    model = (d.get("model") or "-").strip().replace("|", "/")
    print("|".join([d["name"], human, str(size), str(int(bool(d.get("rm")))), d.get("tran") or "-", model]))
'
}

mapfile -t DISK_LINES < <(list_disks)
if [ "${#DISK_LINES[@]}" -eq 0 ]; then
    echo "ERROR: не найдено ни одного диска" >&2
    exit 1
fi

DISK_CHOICE=""
if [ -t 0 ]; then
    echo "Найденные диски:"
    n=1
    for line in "${DISK_LINES[@]}"; do
        IFS='|' read -r d_name d_size _d_rm _d_tran d_model <<< "$line"
        printf '  %d) %-14s %8s  %-4s %s\n' "$n" "$d_name" "$d_size" "${_d_tran:-}" "$d_model"
        n=$((n + 1))
    done
    read -r -p "На какой диск ставить? (номер, Enter = 1; данные на нём будут стёрты): " DISK_CHOICE || true
fi
DISK_CHOICE="${DISK_CHOICE:-1}"
if ! [[ "$DISK_CHOICE" =~ ^[0-9]+$ ]] || [ "$DISK_CHOICE" -lt 1 ] || [ "$DISK_CHOICE" -gt "${#DISK_LINES[@]}" ]; then
    echo "ERROR: некорректный номер диска: '$DISK_CHOICE'" >&2
    exit 1
fi
IFS='|' read -r INSTALL_DISK DISK_SIZE_HUMAN _DISK_SIZE_BYTES _DISK_RM _DISK_TRAN DISK_MODEL <<< "${DISK_LINES[$((DISK_CHOICE - 1))]}"
export INSTALL_DISK
echo "Выбран диск: $INSTALL_DISK ($DISK_SIZE_HUMAN $DISK_MODEL)"

# Остатки прошлой попытки установки могут держать /mnt занятым и мешать
# разметке — размонтируем перед запуском archinstall.
echo "=== Чистим возможные остатки прошлой установки ==="
umount -R /mnt 2>/dev/null || true

bash gen-config.sh
archinstall --config archinstall-config.json --creds archinstall-creds.json --silent

# --- проверка, что установка действительно попала на выбранный диск ---
echo "=== Проверка установки ==="
lsblk -f "$INSTALL_DISK" || true
if ! lsblk -ln -o FSTYPE "$INSTALL_DISK" | grep -qx ext4; then
    echo "ERROR: на $INSTALL_DISK не найден ext4-раздел — установка не завершилась" >&2
    exit 1
fi
echo "OK: система установлена на $INSTALL_DISK"

cat <<'EOF'

============================================================
Первый этап готов — установлена только базовая система.
Hyprland/Noctalia, программы, zsh, автологин и т.д. ставит второй этап.

Перезагрузись и выполни (можно из текстового TTY, Hyprland для этого
не нужен — Ctrl+Alt+F2, логин pc, пароль из archinstall-creds.json):

  curl -fsSL https://raw.githubusercontent.com/VladMallory/for_oneself/main/arch/hyprland/install-quck-post.sh | sudo bash

Если после перезагрузки чёрный экран с курсором — это нормально до
второго этапа: графический конфиг и автологин ставит именно он.
============================================================
EOF
