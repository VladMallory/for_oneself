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

bash gen-config.sh
archinstall --config archinstall-config.json --creds archinstall-creds.json --silent
