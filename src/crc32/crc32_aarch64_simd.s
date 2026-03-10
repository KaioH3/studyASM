// CRC-32 Hardware — AArch64 (ARMv8-A CRC extension)
// uint32_t crc32_hash_simd(const uint8_t *data, size_t len)
//   x0 = data, x1 = len
//   returns CRC-32 in w0
//
// Uses ARMv8 crc32b/crc32w/crc32x instructions (IEEE 802.3 polynomial).
// Requires -march=armv8-a+crc or hardware CRC support.

    .text
    .global crc32_hash_simd
    .type   crc32_hash_simd, %function
    .arch   armv8-a+crc

crc32_hash_simd:
    mov     w2, #0xFFFFFFFF     // crc = ~0
    cbz     x1, .Lfinalize

    // Process 8 bytes at a time
    cmp     x1, #8
    b.lo    .Lbyte_loop

.Ldword_loop:
    ldr     x3, [x0], #8       // load 8 bytes
    crc32x  w2, w2, x3          // CRC-32 of 8 bytes
    subs    x1, x1, #8
    cmp     x1, #8
    b.hs    .Ldword_loop

.Lbyte_loop:
    cbz     x1, .Lfinalize
    ldrb    w3, [x0], #1
    crc32b  w2, w2, w3
    subs    x1, x1, #1
    b.ne    .Lbyte_loop

.Lfinalize:
    mvn     w0, w2              // crc ^= ~0
    ret

    .size   crc32_hash_simd, . - crc32_hash_simd
