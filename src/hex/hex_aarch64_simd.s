// Hex encode SIMD — AArch64 (NEON)
// size_t hex_encode_simd(const uint8_t *data, size_t len, char *out)
//   x0 = data, x1 = len, x2 = out
//   returns output length in x0
//
// Uses NEON tbl for parallel nibble-to-hex lookup.

    .text
    .global hex_encode_simd
    .type   hex_encode_simd, %function

hex_encode_simd:
    mov     x3, x2              // x3 = out pointer
    mov     x4, #0              // output count

    // Load hex lookup table into v0
    adr     x5, .Lhex_lut
    ld1     {v0.16b}, [x5]

    // Load nibble mask
    movi    v3.16b, #0x0F

    // Process 16 bytes at a time
    cmp     x1, #16
    b.lo    .Lscalar

.Lsimd_loop:
    ld1     {v1.16b}, [x0], #16    // load 16 input bytes

    // Split nibbles
    ushr    v2.16b, v1.16b, #4     // high nibbles
    and     v1.16b, v1.16b, v3.16b // low nibbles

    // Lookup hex chars
    tbl     v4.16b, {v0.16b}, v2.16b   // hex for high nibbles
    tbl     v5.16b, {v0.16b}, v1.16b   // hex for low nibbles

    // Interleave: zip high and low
    zip1    v6.16b, v4.16b, v5.16b     // first 16 chars
    zip2    v7.16b, v4.16b, v5.16b     // next 16 chars

    // Store 32 hex chars
    st1     {v6.16b, v7.16b}, [x3], #32

    add     x4, x4, #32
    subs    x1, x1, #16
    cmp     x1, #16
    b.hs    .Lsimd_loop

.Lscalar:
    cbz     x1, .Ldone

    adr     x5, .Lhex_lut

.Lscalar_loop:
    ldrb    w6, [x0], #1
    lsr     w7, w6, #4
    and     w6, w6, #0x0f
    ldrb    w7, [x5, x7]
    strb    w7, [x3], #1
    ldrb    w6, [x5, x6]
    strb    w6, [x3], #1
    add     x4, x4, #2
    subs    x1, x1, #1
    b.ne    .Lscalar_loop

.Ldone:
    mov     x0, x4
    ret

    .size   hex_encode_simd, . - hex_encode_simd

    .section .rodata
    .align 4
.Lhex_lut:
    .ascii  "0123456789abcdef"
