// FNV-1a 64-bit hash — AArch64 (GAS, AAPCS64)
// uint64_t fnv1a_hash(const uint8_t *data, size_t len)
//   x0 = data pointer
//   x1 = length
//   returns hash in x0

    .text
    .global fnv1a_hash
    .type   fnv1a_hash, %function

fnv1a_hash:
    // Load FNV offset basis: 0xcbf29ce484222325
    mov     x2, #0x2325
    movk    x2, #0x8422, lsl #16
    movk    x2, #0x9ce4, lsl #32
    movk    x2, #0xcbf2, lsl #48

    cbz     x1, .Ldone              // if len == 0, return basis

    // Load FNV prime: 0x00000100000001b3
    mov     x3, #0x01b3
    movk    x3, #0x0000, lsl #16
    movk    x3, #0x0100, lsl #32

.Lloop:
    ldrb    w4, [x0], #1            // byte = *data++
    eor     x2, x2, x4             // hash ^= byte
    mul     x2, x2, x3             // hash *= prime
    subs    x1, x1, #1             // len--
    b.ne    .Lloop

.Ldone:
    mov     x0, x2                  // return hash
    ret

    .size   fnv1a_hash, . - fnv1a_hash
