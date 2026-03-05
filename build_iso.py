"""
build_iso.py — Создаёт загрузочный ISO (El Torito) из rucos.img.
Использует pycdlib. Если pycdlib не установлен — ставит его.
"""
import subprocess
import sys
import os

# Устанавливаем pycdlib если нужно
try:
    import pycdlib
except ImportError:
    print("       Installing pycdlib...")
    subprocess.check_call([sys.executable, '-m', 'pip', 'install', 'pycdlib', '-q'])
    import pycdlib

IMG_FILE = 'rucos.img'
ISO_FILE = 'rucos.iso'

if not os.path.exists(IMG_FILE):
    print(f"ERROR: {IMG_FILE} not found")
    sys.exit(1)

iso = pycdlib.PyCdlib()
iso.new(interchange_level=1)

# Добавляем rucos.img на ISO
with open(IMG_FILE, 'rb') as f:
    img_data = f.read()

iso.add_fp(
    open(IMG_FILE, 'rb'),
    len(img_data),
    '/RUCOS.IMG;1'
)

# Добавляем El Torito boot record (floppy emulation 1.44MB)
iso.add_eltorito(
    '/RUCOS.IMG;1',
    media_name='floppy'
)

iso.write(ISO_FILE)
iso.close()

print(f"       ISO image: {ISO_FILE} ({os.path.getsize(ISO_FILE)} bytes)")
