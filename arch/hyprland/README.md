# Arch установка (Hyprland + Noctalia)
## Шаг 1 — чистый Arch без конфигов (в live ISO)

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/VladMallory/for_oneself/main/arch/hyprland/install-quck-live.sh)
```

Скрипт спросит размер swap в ГБ (по умолчанию 20), какая у вас видеокарта
(например `amd`, `intel`, `nvidia`) и нужно ли настроить MX Master 3S
(logiops: боковая кнопка -> клик колесиком). Затем через `reflector` выберет
10 самых быстрых HTTPS-зеркал России, скачает репозиторий архивом и запустит
`archinstall` с готовым конфигом.

**Важно:** шаг 1 ставит только базовую систему. Hyprland/Noctalia, программы,
zsh, автологин и остальные настройки ставит шаг 2. До него после перезагрузки
может быть чёрный экран с курсором — это ожидаемо.

# Шаг 2 — конфиги и всё остальное (в установленной системе)
Hyprland для этого не нужен: перезагрузись, нажми `Ctrl+Alt+F2`, войди как
`pc` и выполни:

## Автоматический вариант
```bash
curl -fsSL https://raw.githubusercontent.com/vladmallory/for_oneself/main/arch/hyprland/install-quck-post.sh | sudo bash
```

## Вручную
```bash
sudo pacman -Syu --needed git
git clone https://github.com/VladMallory/for_oneself.git
cd for_oneself/arch/hyprland
./install.sh
```
