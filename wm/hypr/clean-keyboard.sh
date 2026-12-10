#!/bin/bash
# clean-keyboard.sh — отключить встроенную клавиатуру и тачпад на 10 сек,
# чтобы протереть. Внешние Logitech / CX 2.4G остаются включены — это страховка.
KBD="at-translated-set-2-keyboard"
PAD="gxtp7863:00-27c6:01e0-touchpad"
PAD_MOUSE="gxtp7863:00-27c6:01e0-mouse"

enable() {
  hyprctl keyword "device [$KBD]:enabled" 1 >/dev/null
  hyprctl keyword "device [$PAD]:enabled" 1 >/dev/null
  hyprctl keyword "device [$PAD_MOUSE]:enabled" 1 >/dev/null
}
trap enable EXIT   # включит обратно даже при ошибке/обрыве

hyprctl notify 0 10000 "rgb(fabd2f)" "Протирай — ввод отключен на 10 сек" >/dev/null
hyprctl keyword "device [$KBD]:enabled" 0 >/dev/null
hyprctl keyword "device [$PAD]:enabled" 0 >/dev/null
hyprctl keyword "device [$PAD_MOUSE]:enabled" 0 >/dev/null
sleep 10
