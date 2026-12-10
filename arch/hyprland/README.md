# Arch установка (Hyprland + Noctalia)
## Шаг 1 — чистый Arch без конфигов (в live ISO)

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/VladMallory/for_oneself/main/arch/hyprland/install-quck-live.sh)
```

Скрипт спросит размер swap в ГБ (по умолчанию 20), драйвер видеокарты
(Intel / AMD / NVIDIA / виртуалка / все open-source) и нужно ли ставить драйвер
Logitech MX Master 3S (logiops: боковая кнопка -> клик колесиком). Затем через
`reflector` выберет 10 самых быстрых HTTPS-зеркал России, скачает репозиторий
архивом и запустит `archinstall` с готовым конфигом.

# Шаг 2 — конфиги и всё остальное (в установленной системе)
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
