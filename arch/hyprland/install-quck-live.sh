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
if [ -t 0 ]; then
    printf 'Нужно ли настроить MX Master 3S? [Yes/no]: '
    read -r LOGI_ANSWER || true
fi
case "${LOGI_ANSWER,,}" in
    no|n|нет|0|false) INSTALL_LOGIOPS=0 ;;
    *)                INSTALL_LOGIOPS=1 ;;
esac
export INSTALL_LOGIOPS

bash gen-config.sh
archinstall --config archinstall-config.json --creds archinstall-creds.json --silent
