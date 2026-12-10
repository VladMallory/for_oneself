#!/bin/bash

set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/common.sh"

log "=== Rust (rustup через зеркало Tsinghua) ==="
source "$HOME/.cargo/env" 2>/dev/null || true
export RUSTUP_DIST_SERVER=https://mirrors.tuna.tsinghua.edu.cn/rustup
export RUSTUP_UPDATE_ROOT=https://mirrors.tuna.tsinghua.edu.cn/rustup/rustup
if ! command -v cargo &> /dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y \
        || { log "ОШИБКА: не удалось установить Rust"; exit 1; }
    source "$HOME/.cargo/env" 2>/dev/null || true
fi

log "=== Cargo: зеркало crates.io (Tsinghua) ==="
mkdir -p "$HOME/.cargo"
if ! grep -q "source.crates-io" "$HOME/.cargo/config.toml" 2>/dev/null; then
    cat >> "$HOME/.cargo/config.toml" << 'EOF'

[source.crates-io]
replace-with = "tuna"

[source.tuna]
registry = "sparse+https://mirrors.tuna.tsinghua.edu.cn/crates.io-index/"
EOF
fi

log "=== rust-src для rust-analyzer ==="
if command -v rustup &> /dev/null && ! rustup component list --installed 2>/dev/null | grep -q '^rust-src$'; then
    rustup component add rust-src || log "ВНИМАНИЕ: не удалось установить rust-src"
fi

log "=== Docker и Compose ==="
sudo pacman -S --needed --noconfirm docker docker-compose docker-buildx

log "=== Make ==="
sudo pacman -S --needed --noconfirm make

log "=== Lazygit ==="
if ! command -v lazygit &> /dev/null; then
    go install -v github.com/jesseduffield/lazygit@latest
fi

log "=== Инструменты Go ==="
command -v gofumpt &> /dev/null || go install -v mvdan.cc/gofumpt@latest
command -v golangci-lint &> /dev/null || go install -v github.com/golangci/golangci-lint/cmd/golangci-lint@latest

log "=== Настройка Docker ==="
sudo systemctl enable --now docker.service
if ! getent group docker | grep -q "\b${USER}\b"; then
    sudo usermod -aG docker "$USER"
    log "Пользователь добавлен в группу docker. Перелогиньтесь или выполните 'newgrp docker'"
fi

log "=== Go в PATH ==="
if ! grep -q "go/bin" "$HOME/.zshrc" 2>/dev/null; then
    cat >> "$HOME/.zshrc" << 'EOF'

# Go
export PATH=$PATH:$HOME/go/bin
EOF
fi

log "Dev-окружение готово"
