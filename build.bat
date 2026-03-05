@echo off
REM ============================================================
REM  RUC-OS Build Script (Windows)
REM  Собирает boot.bin, kernel.bin, rucos.img (1.44MB floppy)
REM ============================================================

set NASM=nasm-2.16.03\nasm.exe
set IMG=rucos.img
set BOOT=boot.bin
set KERNEL=kernel.bin

echo ==========================================
echo   RUC-OS Build System
echo ==========================================

REM --- Компиляция загрузчика ---
echo [1/4] Assembling bootloader...
%NASM% -f bin boot.asm -o %BOOT%
if errorlevel 1 (
    echo ERROR: Failed to assemble boot.asm
    exit /b 1
)
echo       OK: %BOOT% created.

REM --- Компиляция ядра ---
echo [2/4] Assembling kernel...
%NASM% -f bin kernel.asm -o %KERNEL%
if errorlevel 1 (
    echo ERROR: Failed to assemble kernel.asm
    exit /b 1
)
echo       OK: %KERNEL% created.

REM --- Создание образа дискеты 1.44MB ---
echo [3/4] Creating floppy image (%IMG%)...
python build_img.py
if errorlevel 1 (
    echo ERROR: Failed to create %IMG%
    exit /b 1
)
echo       OK: %IMG% created.

REM --- Создание ISO (El Torito) ---
echo [4/4] Creating ISO image...
python build_iso.py
if errorlevel 1 (
    echo ERROR: Failed to create ISO
    exit /b 1
)

echo.
echo ==========================================
echo   BUILD SUCCESSFUL!
echo   rucos.img  - Floppy disk image (1.44MB)
echo   rucos.iso  - Bootable ISO (El Torito)
echo ==========================================
