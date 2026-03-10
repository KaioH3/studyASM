#!/bin/bash
set -e

echo "Installing cross-compilation toolchains and QEMU..."
sudo apt-get update
sudo apt-get install -y \
    nasm \
    gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu \
    gcc-riscv64-linux-gnu binutils-riscv64-linux-gnu \
    qemu-user qemu-user-binfmt

echo "Verifying installations..."
nasm --version
aarch64-linux-gnu-gcc --version | head -1
riscv64-linux-gnu-gcc --version | head -1
qemu-aarch64 --version | head -1
qemu-riscv64 --version | head -1

echo "All toolchains installed successfully."
