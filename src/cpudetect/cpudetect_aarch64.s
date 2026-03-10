// CPU feature detection for AArch64
// Uses MRS to read ID_AA64ISAR0_EL1 (trapped & emulated by Linux kernel >= 4.11)
// All functions return 1 if feature present, 0 otherwise

    .text

// ─── cpu_has_sse42 ───
// Not applicable on AArch64, always returns 0
    .global cpu_has_sse42
    .type   cpu_has_sse42, %function
cpu_has_sse42:
    mov     w0, #0
    ret
    .size   cpu_has_sse42, . - cpu_has_sse42

// ─── cpu_has_avx2 ───
// Not applicable on AArch64, always returns 0
    .global cpu_has_avx2
    .type   cpu_has_avx2, %function
cpu_has_avx2:
    mov     w0, #0
    ret
    .size   cpu_has_avx2, . - cpu_has_avx2

// ─── cpu_has_aesni ───
// Check AES in ID_AA64ISAR0_EL1 bits [7:4]
// 0b0001 = AES, 0b0010 = AES+PMULL
    .global cpu_has_aesni
    .type   cpu_has_aesni, %function
cpu_has_aesni:
    mrs     x0, id_aa64isar0_el1
    ubfx    x0, x0, #4, #4     // extract bits [7:4]
    cmp     x0, #0
    cset    w0, ne              // 1 if any AES support
    ret
    .size   cpu_has_aesni, . - cpu_has_aesni

// ─── cpu_has_sha ───
// Check SHA2 in ID_AA64ISAR0_EL1 bits [15:12]
// 0b0001 = SHA-256
    .global cpu_has_sha
    .type   cpu_has_sha, %function
cpu_has_sha:
    mrs     x0, id_aa64isar0_el1
    ubfx    x0, x0, #12, #4    // extract bits [15:12]
    cmp     x0, #0
    cset    w0, ne              // 1 if any SHA2 support
    ret
    .size   cpu_has_sha, . - cpu_has_sha

// ─── cpu_has_vnni ───
// AVX-VNNI is x86-only; always returns 0 on AArch64
    .global cpu_has_vnni
    .type   cpu_has_vnni, %function
cpu_has_vnni:
    mov     w0, #0
    ret
    .size   cpu_has_vnni, . - cpu_has_vnni
