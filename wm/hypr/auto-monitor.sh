#!/bin/bash
# auto-monitor.sh — встроенный экран (eDP-1) горит только когда внешний HDMI отключён.
#   Любой HDMI подключён -> HDMI основной, eDP-1 полностью выключается;
#   HDMI выдернут       -> eDP-1 единственный, столы с ушедшего монитора переносятся на него.
# Вызывается при старте Hyprland, по hotplug-событиям (hyprland.lua)
# и кнопкой "починить столы" (fix-monitor.sh).
# Скрипт идемпотентен: если состояние уже нужное, ничего не делает.
# DRM_ROOT можно переопределить для тестов: DRM_ROOT=/tmp/fake ./auto-monitor.sh
#
# В Hyprland 0.57 старый `hyprctl keyword monitor ...` больше не работает,
# поэтому конфигурация мониторов меняется через Lua: hyprctl eval 'hl.monitor({...})'.

set -u

DRM="${DRM_ROOT:-/sys/class/drm}"

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-auto-monitor.lock"
flock -n 9 || exit 0

# Подключённые HDMI-выходы: HDMI-A-1, HDMI-A-2, ... (первый считаем основным)
mapfile -t HDMI < <(
    for f in "$DRM"/*-HDMI-A-*/status; do
        [ -e "$f" ] || continue
        grep -qx connected "$f" 2>/dev/null || continue
        name=$(basename "$(dirname "$f")")
        printf '%s\n' "${name#*-}"
    done | sort -V
)

PRIMARY="${HDMI[0]:-}"

# Желаемый режим основного HDMI (75 Гц). Можно переопределить:
#   PRIMARY_MODE=1920x1080@60 ./auto-monitor.sh
PRIMARY_MODE="${PRIMARY_MODE:-2560x1440@74.96}"

# Если такого режима у монитора нет — откатываемся на preferred.
primary_mode() {
    if hyprctl monitors -j 2>/dev/null |
        jq -e --arg p "$PRIMARY" --arg m "$PRIMARY_MODE" \
            '.[] | select(.name == $p) | .availableModes[] | select(startswith($m))' >/dev/null; then
        printf '%s' "$PRIMARY_MODE"
    else
        printf 'preferred'
    fi
}

# eDP есть в списке активных (включённых) мониторов?
edp_active() {
    hyprctl monitors -j 2>/dev/null | jq -e '.[] | select(.name == "eDP-1")' >/dev/null
}

mon() {
    hyprctl eval "hl.monitor({ $1 })" >/dev/null 2>&1
}

move_ws() {
    hyprctl eval "hl.dispatch(hl.dsp.workspace.move({ workspace = $1, monitor = \"$2\" }))" >/dev/null 2>&1
}

if [ -n "$PRIMARY" ]; then
    # уже выключен и основной HDMI уже на месте — выходим, чтобы не дёргать вывод зря
    if ! edp_active &&
        hyprctl monitors -j 2>/dev/null | jq -e --arg p "$PRIMARY" '.[] | select(.name == $p)' >/dev/null; then
        exit 0
    fi

    # основной HDMI: 75 Гц (или preferred, если режима нет), левый верхний угол
    mon "output = \"$PRIMARY\", mode = \"$(primary_mode)\", position = \"0x0\", scale = 1"

    # остальные подключённые HDMI — Hyprland расставит автоматически
    for out in "${HDMI[@]:1}"; do
        mon "output = \"$out\", mode = \"preferred\", position = \"auto\", scale = 1"
    done

    # пока eDP ещё включён — снимаем с него столы, чтобы они не зависли
    hyprctl workspaces -j 2>/dev/null |
        jq -r '.[] | select(.monitor == "eDP-1") | .id' |
        while read -r ws; do
            [ -n "$ws" ] && move_ws "$ws" "$PRIMARY"
        done

    mon 'output = "eDP-1", disabled = true'
else
    # HDMI нет: eDP уже включён и не зеркалит — ничего не делаем
    mirror=$(hyprctl monitors -j 2>/dev/null |
        jq -r '.[] | select(.name == "eDP-1") | .mirrorOf' 2>/dev/null)
    if edp_active && [ "$mirror" = "none" ]; then
        exit 0
    fi

    mon 'output = "eDP-1", disabled = false, mode = "preferred", position = "0x0", scale = 1'

    # столы, оставшиеся без монитора, — на eDP
    monitors=$(hyprctl monitors -j 2>/dev/null | jq -c '[.[].name]')
    hyprctl workspaces -j 2>/dev/null |
        jq -r --argjson mons "$monitors" '.[] | .monitor as $m | select($m == null or $m == "" or ($mons | index($m) | not)) | .id' |
        while read -r ws; do
            [ -n "$ws" ] && move_ws "$ws" eDP-1
        done
fi
