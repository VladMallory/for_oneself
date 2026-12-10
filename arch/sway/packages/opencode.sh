#!/bin/bash

set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/common.sh"

log "=== Установка/обновление opencode (v2) ==="
curl -fsSL https://opencode.ai/v2/install | bash

if [ ! -x "$HOME/.opencode/bin/opencode" ]; then
    log "ОШИБКА: opencode не установлен"
    exit 1
fi

log "opencode установлен: $("$HOME/.opencode/bin/opencode" --version 2>/dev/null | head -n1)"
