# ============================================================
#  RUC-OS Makefile
#  Сборка: make (требует NASM в PATH или в nasm-2.16.03/)
# ============================================================

NASM     = nasm-2.16.03/nasm.exe
PYTHON   = python
BOOT     = boot.bin
KERNEL   = kernel.bin
IMG      = rucos.img
ISO      = rucos.iso

.PHONY: all clean

all: $(ISO)
	@echo ""
	@echo "=========================================="
	@echo "  BUILD SUCCESSFUL!"
	@echo "  $(IMG)  - Floppy disk image (1.44MB)"
	@echo "  $(ISO)  - Bootable ISO (El Torito)"
	@echo "=========================================="

$(BOOT): boot.asm
	$(NASM) -f bin $< -o $@

$(KERNEL): kernel.asm
	$(NASM) -f bin $< -o $@

$(IMG): $(BOOT) $(KERNEL)
	$(PYTHON) build_img.py

$(ISO): $(IMG)
	$(PYTHON) build_iso.py

clean:
	del /Q $(BOOT) $(KERNEL) $(IMG) $(ISO) 2>nul || true
