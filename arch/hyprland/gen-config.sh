#!/bin/bash
# Generate archinstall-config.json with auto-detected disk and correct sizes.
# Run as root on Arch ISO BEFORE archinstall.
#   bash gen-config.sh
#   archinstall --config archinstall-config.json --creds archinstall-creds.json

set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$DIR/archinstall-config.json"

# --- detect first non-loop disk (prefer NVMe) ---
detect_disk() {
    # -b: размер в байтах, чтобы не зависеть от локали ("476,9G") и округления.
    lsblk -d -b -o NAME,SIZE,TYPE,RM,TRAN -J -p 2>/dev/null | python3 -c "
import json, sys
data = json.load(sys.stdin)
disks = [d for d in data['blockdevices'] if d['type'] == 'disk']
# не трогаем загрузочную флешку: предпочитаем внутренние не-USB диски
internal = [d for d in disks if not d.get('rm') and d.get('tran') != 'usb']
disks = internal or disks
# sort: nvme first, then others
disks.sort(key=lambda d: 0 if 'nvme' in d['name'] else 1)
if not disks:
    print('', end='')
    sys.exit(1)
print(disks[0]['name'], disks[0]['size'])
" || {
        echo "ERROR: no disk detected" >&2
        exit 1
    }
}

if [ -n "${INSTALL_DISK:-}" ]; then
    DEVICE="$INSTALL_DISK"
    if [ ! -b "$DEVICE" ]; then
        echo "ERROR: $DEVICE не является блочным устройством" >&2
        exit 1
    fi
    if [ "$(lsblk -dno TYPE "$DEVICE" 2>/dev/null | tr -d ' ')" != "disk" ]; then
        echo "ERROR: $DEVICE не является целым диском" >&2
        exit 1
    fi
    SIZE_BYTES="$(lsblk -b -dno SIZE "$DEVICE" 2>/dev/null)"
    if [ -z "$SIZE_BYTES" ]; then
        echo "ERROR: не удалось определить размер $DEVICE" >&2
        exit 1
    fi
else
    read DEVICE SIZE_BYTES <<< "$(detect_disk)"
fi
echo "Detected: $DEVICE  $SIZE_BYTES bytes" >&2

# --- size in MiB (exact, no rounding past the end of the disk) ---
TOTAL_MIB=$(( SIZE_BYTES / 1048576 ))

# --- swap size in GiB (задаётся в install-quck-live.sh, по умолчанию 20) ---
SWAP_GB="${SWAP_GB:-20}"
if ! [[ "$SWAP_GB" =~ ^[0-9]+$ ]] || [ "$SWAP_GB" -lt 1 ]; then
    echo "ERROR: SWAP_GB должен быть целым числом >= 1 (ГБ), получено: '$SWAP_GB'" >&2
    exit 1
fi

# --- partition sizes in MiB ---
BOOT_MIB=1024
SWAP_MIB=$((SWAP_GB * 1024))
BOOT_START=1
SWAP_START=$((BOOT_START + BOOT_MIB))
ROOT_START=$((SWAP_START + SWAP_MIB))
ROOT_START_MIB=$ROOT_START
AVAILABLE=$((TOTAL_MIB - 1))  # 1 MiB for GPT backup
ROOT_MIB=$((AVAILABLE - ROOT_START))

MIN_ROOT_MIB=10240
if [ "$ROOT_MIB" -lt "$MIN_ROOT_MIB" ]; then
    echo "ERROR: на диске $DEVICE ($TOTAL_MIB МиБ) слишком мало места для swap ${SWAP_GB} ГБ:" >&2
    echo "       под корень остаётся $ROOT_MIB МиБ, нужно минимум $MIN_ROOT_MIB МиБ." >&2
    echo "       Уменьши SWAP_GB (например, SWAP_GB=8) и запусти скрипт снова." >&2
    exit 1
fi

echo "Layout: ${BOOT_MIB}MiB boot + ${SWAP_MIB}MiB swap + ${ROOT_MIB}MiB root (${TOTAL_MIB}MiB total)" >&2

# --- драйвер видеокарты (выбирается в install-quck-live.sh) ---
GPU_KEY="${GPU_KEY:-intel}"
case "$GPU_KEY" in
    intel)   GFX_DRIVER="Intel (open-source)" ;;
    amd)     GFX_DRIVER="AMD / ATI (open-source)" ;;
    nvidia)  GFX_DRIVER="Nvidia (open kernel module for newer GPUs, Turing+)" ;;
    nouveau) GFX_DRIVER="Nvidia (open-source nouveau driver)" ;;
    vm)      GFX_DRIVER="VirtualBox (open-source)" ;;
    all)     GFX_DRIVER="All open-source" ;;
    *)
        echo "WARN: неизвестный GPU_KEY='$GPU_KEY', использую Intel (open-source)" >&2
        GPU_KEY=intel
        GFX_DRIVER="Intel (open-source)"
        ;;
esac

# --- драйвер мыши Logitech (logiops), 1/0 ---
INSTALL_LOGIOPS="${INSTALL_LOGIOPS:-1}"
case "$INSTALL_LOGIOPS" in
    0|1) ;;
    *) INSTALL_LOGIOPS=1 ;;
esac

echo "Drivers: gfx='"$GFX_DRIVER"', logiops=$INSTALL_LOGIOPS" >&2

# --- generate JSON ---
cat > "$OUT" <<JSONEOF
{
  "archinstall-language": "English",
  "audio_config": { "audio": "pipewire" },
  "bootloader_config": {
    "bootloader": "Grub",
    "uki": false,
    "removable": false
  },
  "debug": false,
  "disk_config": {
    "config_type": "default_layout",
    "device_modifications": [
      {
        "device": "$DEVICE",
        "partitions": [
          {
            "btrfs": [],
            "flags": ["boot", "esp"],
            "fs_type": "fat32",
            "size": { "sector_size": { "value": 512, "unit": "B" }, "unit": "MiB", "value": $BOOT_MIB },
            "mount_options": [],
            "mountpoint": "/boot",
            "start": { "sector_size": { "value": 512, "unit": "B" }, "unit": "MiB", "value": $BOOT_START },
            "status": "create",
            "type": "primary",
            "dev_path": null,
            "obj_id": "11111111-1111-1111-1111-111111111111"
          },
          {
            "btrfs": [],
            "flags": ["swap"],
            "fs_type": "linux-swap",
            "size": { "sector_size": { "value": 512, "unit": "B" }, "unit": "MiB", "value": $SWAP_MIB },
            "mount_options": [],
            "mountpoint": null,
            "start": { "sector_size": { "value": 512, "unit": "B" }, "unit": "MiB", "value": $SWAP_START },
            "status": "create",
            "type": "primary",
            "dev_path": null,
            "obj_id": "22222222-2222-2222-2222-222222222222"
          },
          {
            "btrfs": [],
            "flags": [],
            "fs_type": "ext4",
            "size": { "sector_size": { "value": 512, "unit": "B" }, "unit": "MiB", "value": $ROOT_MIB },
            "mount_options": [],
            "mountpoint": "/",
            "start": { "sector_size": { "value": 512, "unit": "B" }, "unit": "MiB", "value": $ROOT_START },
            "status": "create",
            "type": "primary",
            "dev_path": null,
            "obj_id": "33333333-3333-3333-3333-333333333333"
          }
        ],
        "wipe": true
      }
    ]
  },
  "hostname": "arch-pc",
  "kernels": ["linux"],
  "locale_config": {
    "kb_layout": "us",
    "sys_enc": "UTF-8",
    "sys_lang": "ru_RU"
  },
  "mirror_config": {
    "mirror_regions": { "Russia": [] },
    "optional_repositories": ["multilib"]
  },
  "network_config": { "type": "nm" },
  "no_pkg_lookups": false,
  "ntp": true,
  "offline": false,
  "packages": ["bluez", "bluez-utils", "cups", "cups-pdf", "print-manager", "system-config-printer"],
  "pacman_config": {
    "color": true,
    "parallel_downloads": 10
  },
  "custom_commands": [
    "{ echo GPU_KEY=$GPU_KEY; echo INSTALL_LOGIOPS=$INSTALL_LOGIOPS; } > /etc/arch-setup.env"
  ],
  "profile_config": {
        "profile": { "details": ["Hyprland"], "main": "Desktop" },
        "gfx_driver": "$GFX_DRIVER",
        "greeter": "ly"
  },
  "script": "guided",
  "silent": false,
  "swap": false,
  "timezone": "Asia/Vladivostok",
  "version": "2.8.6"
}
JSONEOF

echo "Generated: $OUT" >&2
