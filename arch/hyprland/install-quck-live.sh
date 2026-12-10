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
case "$GPU_DETECTED" in
    intel)  GPU_DEFAULT=1 ;;
    amd)    GPU_DEFAULT=2 ;;
    nvidia) GPU_DEFAULT=3 ;;
    *)      GPU_DEFAULT=6 ;;
esac

if [ -t 0 ]; then
    echo "Какой драйвер видеокарты поставить?"
    echo "  1) Intel (open-source)"
    echo "  2) AMD / ATI (open-source)"
    echo "  3) NVIDIA (open kernel module, Turing+)"
    echo "  4) NVIDIA (nouveau, open-source)"
    echo "  5) VirtualBox / виртуалка (open-source)"
    echo "  6) Все open-source драйверы"
    read -r -p "Номер [$GPU_DEFAULT]: " GPU_CHOICE || true
fi

case "${GPU_CHOICE:-$GPU_DEFAULT}" in
    1) GPU_KEY=intel ;;
    2) GPU_KEY=amd ;;
    3) GPU_KEY=nvidia ;;
    4) GPU_KEY=nouveau ;;
    5) GPU_KEY=vm ;;
    6) GPU_KEY=all ;;
    *) GPU_KEY="$GPU_DETECTED" ;;
esac
export GPU_KEY

# --- драйвер мыши Logitech MX Master 3S (logiops) ---
INSTALL_LOGIOPS=1
if [ -t 0 ]; then
    read -r -p "Ставить драйвер Logitech MX Master 3S (боковая кнопка -> колесо)? [Y/n]: " LOGI_ANSWER || true
fi
case "${LOGI_ANSWER:-y}" in
    [nN]*) INSTALL_LOGIOPS=0 ;;
    *)     INSTALL_LOGIOPS=1 ;;
esac
export INSTALL_LOGIOPS

bash gen-config.sh
archinstall --config archinstall-config.json --creds archinstall-creds.json --silent
