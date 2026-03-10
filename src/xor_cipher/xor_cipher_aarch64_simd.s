// XOR cipher SIMD — AArch64 (NEON)
// void xor_cipher_simd(uint8_t *data, size_t len, const uint8_t *key, size_t key_len)
//   x0 = data, x1 = len, x2 = key, x3 = key_len
//
// Strategy: expand key to 16 bytes, use NEON eor for 16 bytes/iteration.

    .text
    .global xor_cipher_simd
    .type   xor_cipher_simd, %function

xor_cipher_simd:
    cbz     x1, .Ldone
    cbz     x3, .Ldone

    stp     x19, x20, [sp, #-48]!
    stp     x21, x22, [sp, #16]
    str     x23, [sp, #32]

    mov     x19, x0             // data
    mov     x20, x1             // len
    mov     x21, x2             // key
    mov     x22, x3             // key_len

    // Build 16-byte expanded key on stack
    sub     sp, sp, #16
    mov     x4, #0              // offset
.Lfill_key:
    cmp     x4, #16
    b.eq    .Lkey_done
    udiv    x5, x4, x22        // x5 = offset / key_len
    msub    x5, x5, x22, x4    // x5 = offset % key_len
    ldrb    w6, [x21, x5]
    strb    w6, [sp, x4]
    add     x4, x4, #1
    b       .Lfill_key

.Lkey_done:
    // Load expanded key into v0
    ld1     {v0.16b}, [sp]
    add     sp, sp, #16

    mov     x0, x19
    mov     x1, x20

    // Process 16 bytes at a time
    cmp     x1, #16
    b.lo    .Lscalar_setup

.Lsimd_loop:
    ld1     {v1.16b}, [x0]     // load 16 data bytes
    eor     v1.16b, v1.16b, v0.16b  // XOR
    st1     {v1.16b}, [x0], #16     // store and advance
    subs    x1, x1, #16
    cmp     x1, #16
    b.hs    .Lsimd_loop

.Lscalar_setup:
    cbz     x1, .Lsimd_done

    // Key offset for remainder
    sub     x4, x20, x1        // bytes_processed
    udiv    x5, x4, x22
    msub    x5, x5, x22, x4    // key_offset = bytes_processed % key_len

.Lscalar_loop:
    ldrb    w6, [x0]
    ldrb    w7, [x21, x5]
    eor     w6, w6, w7
    strb    w6, [x0], #1
    add     x5, x5, #1
    cmp     x5, x22
    csel    x5, xzr, x5, eq
    subs    x1, x1, #1
    b.ne    .Lscalar_loop

.Lsimd_done:
    ldr     x23, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #48
.Ldone:
    ret

    .size   xor_cipher_simd, . - xor_cipher_simd
