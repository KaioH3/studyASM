# CPU feature detection for RISC-V 64
# No standard user-mode feature detection mechanism
# Returns 0 for all x86/ARM-specific features

    .text

# ─── cpu_has_sse42 ───
    .global cpu_has_sse42
    .type   cpu_has_sse42, @function
cpu_has_sse42:
    li      a0, 0
    ret
    .size   cpu_has_sse42, . - cpu_has_sse42

# ─── cpu_has_avx2 ───
    .global cpu_has_avx2
    .type   cpu_has_avx2, @function
cpu_has_avx2:
    li      a0, 0
    ret
    .size   cpu_has_avx2, . - cpu_has_avx2

# ─── cpu_has_aesni ───
    .global cpu_has_aesni
    .type   cpu_has_aesni, @function
cpu_has_aesni:
    li      a0, 0
    ret
    .size   cpu_has_aesni, . - cpu_has_aesni

# ─── cpu_has_sha ───
    .global cpu_has_sha
    .type   cpu_has_sha, @function
cpu_has_sha:
    li      a0, 0
    ret
    .size   cpu_has_sha, . - cpu_has_sha

# ─── cpu_has_vnni ───
    .global cpu_has_vnni
    .type   cpu_has_vnni, @function
cpu_has_vnni:
    li      a0, 0
    ret
    .size   cpu_has_vnni, . - cpu_has_vnni
