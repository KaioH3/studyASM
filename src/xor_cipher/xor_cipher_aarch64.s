// XOR cipher — AArch64 (GAS, AAPCS64)
// void xor_cipher(uint8_t *data, size_t len, const uint8_t *key, size_t key_len)
//   x0 = data
//   x1 = len
//   x2 = key
//   x3 = key_len

    .text
    .global xor_cipher
    .type   xor_cipher, %function

xor_cipher:
    cbz     x1, .Ldone              // if len == 0, return
    cbz     x3, .Ldone              // if key_len == 0, return

    mov     x4, #0                  // key index = 0

.Lloop:
    ldrb    w5, [x0]               // data byte
    ldrb    w6, [x2, x4]           // key byte
    eor     w5, w5, w6             // data ^= key
    strb    w5, [x0], #1           // store and advance data

    add     x4, x4, #1             // key_idx++
    cmp     x4, x3                 // if key_idx == key_len
    csel    x4, xzr, x4, eq       // reset to 0

    subs    x1, x1, #1             // len--
    b.ne    .Lloop

.Ldone:
    ret

    .size   xor_cipher, . - xor_cipher
