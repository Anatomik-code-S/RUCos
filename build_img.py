"""
build_img.py — Создаёт образ дискеты 1.44MB с загрузчиком и ядром RUC-OS.
Первые 512 байт = boot.bin (загрузчик)
Сектора 2+ = kernel.bin (ядро)
Остальное = нули (до 1474560 байт = 1.44 MB)
"""
import sys

FLOPPY_SIZE = 1474560  # 1.44 MB
SECTOR_SIZE = 512

try:
    with open('boot.bin', 'rb') as f:
        boot = f.read()
    with open('kernel.bin', 'rb') as f:
        kernel = f.read()
except FileNotFoundError as e:
    print(f"ERROR: {e}")
    sys.exit(1)

if len(boot) != SECTOR_SIZE:
    print(f"ERROR: boot.bin must be exactly {SECTOR_SIZE} bytes, got {len(boot)}")
    sys.exit(1)

# Собираем образ
image = bytearray(FLOPPY_SIZE)
image[0:SECTOR_SIZE] = boot
image[SECTOR_SIZE:SECTOR_SIZE + len(kernel)] = kernel

with open('rucos.img', 'wb') as f:
    f.write(image)

print(f"       Floppy image: boot={len(boot)}B, kernel={len(kernel)}B, total={FLOPPY_SIZE}B")
