// Base64 encode/decode (RFC 4648) — AArch64 (GAS, AAPCS64)
//
// size_t  base64_encode(const uint8_t *data, size_t len, char *out)
// ssize_t base64_decode(const char *b64, size_t len, uint8_t *out)

    .text

// ===== base64_encode =====
    .global base64_encode
    .type   base64_encode, %function

base64_encode:
    stp     x19, x20, [sp, #-32]!
    stp     x21, x22, [sp, #16]

    mov     x19, x2                 // out pointer
    adr     x20, .Lb64_table
    mov     x21, #0                 // output count
    // x0 = data, x1 = len

.Lencode_3:
    cmp     x1, #3
    b.lo    .Lencode_remainder

    ldrb    w3, [x0], #1
    ldrb    w4, [x0], #1
    ldrb    w5, [x0], #1
    sub     x1, x1, #3

    // Combine 3 bytes → 24-bit value in w3
    lsl     w3, w3, #16
    orr     w3, w3, w4, lsl #8
    orr     w3, w3, w5

    // Extract 4 x 6-bit indices
    lsr     w4, w3, #18
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    lsr     w4, w3, #12
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    lsr     w4, w3, #6
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    and     w4, w3, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    add     x21, x21, #4
    b       .Lencode_3

.Lencode_remainder:
    cbz     x1, .Lencode_done

    cmp     x1, #1
    b.eq    .Lencode_1byte

    // 2 bytes remaining
    ldrb    w3, [x0]
    ldrb    w4, [x0, #1]
    lsl     w3, w3, #16
    orr     w3, w3, w4, lsl #8

    lsr     w4, w3, #18
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    lsr     w4, w3, #12
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    lsr     w4, w3, #6
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    mov     w4, #'='
    strb    w4, [x19], #1

    add     x21, x21, #4
    b       .Lencode_done

.Lencode_1byte:
    ldrb    w3, [x0]
    lsl     w3, w3, #16

    lsr     w4, w3, #18
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    lsr     w4, w3, #12
    and     w4, w4, #0x3F
    ldrb    w4, [x20, x4]
    strb    w4, [x19], #1

    mov     w4, #'='
    strb    w4, [x19], #1
    strb    w4, [x19], #1

    add     x21, x21, #4

.Lencode_done:
    mov     x0, x21
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #32
    ret

    .size   base64_encode, . - base64_encode

// ===== base64_decode =====
    .global base64_decode
    .type   base64_decode, %function

base64_decode:
    stp     x19, x20, [sp, #-48]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]

    mov     x19, x2                 // out pointer
    adr     x20, .Lb64_decode_table
    mov     x21, #0                 // output count

    cbz     x1, .Ldecode_done

.Ldecode_4:
    cmp     x1, #4
    b.lo    .Ldecode_error

    // Load and decode first 2 chars (always required)
    ldrb    w3, [x0], #1
    ldrb    w3, [x20, x3]
    cmp     w3, #0xFF
    b.eq    .Ldecode_error

    ldrb    w4, [x0], #1
    ldrb    w4, [x20, w4, uxtw]
    cmp     w4, #0xFF
    b.eq    .Ldecode_error

    orr     w22, w4, w3, lsl #6     // val0<<6 | val1

    // Check 3rd char
    ldrb    w3, [x0], #1
    cmp     w3, #'='
    b.eq    .Ldecode_pad2

    ldrb    w3, [x20, w3, uxtw]
    cmp     w3, #0xFF
    b.eq    .Ldecode_error
    orr     w22, w3, w22, lsl #6    // accumulated<<6 | val2

    // Check 4th char
    ldrb    w3, [x0], #1
    cmp     w3, #'='
    b.eq    .Ldecode_pad1

    ldrb    w3, [x20, w3, uxtw]
    cmp     w3, #0xFF
    b.eq    .Ldecode_error
    orr     w22, w3, w22, lsl #6    // full 24-bit value

    // Output 3 bytes
    lsr     w3, w22, #16
    strb    w3, [x19], #1
    lsr     w3, w22, #8
    strb    w3, [x19], #1
    strb    w22, [x19], #1

    add     x21, x21, #3
    sub     x1, x1, #4
    cbnz    x1, .Ldecode_4
    b       .Ldecode_done

.Ldecode_pad1:
    // 3rd char valid, 4th is '=' → output 2 bytes
    lsr     w3, w22, #10
    strb    w3, [x19], #1
    lsr     w3, w22, #2
    strb    w3, [x19], #1
    add     x21, x21, #2
    b       .Ldecode_done

.Ldecode_pad2:
    // 3rd and 4th are '=' → output 1 byte
    lsr     w3, w22, #4
    strb    w3, [x19], #1
    add     x21, x21, #1
    b       .Ldecode_done

.Ldecode_done:
    mov     x0, x21
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #48
    ret

.Ldecode_error:
    mov     x0, #-1
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #48
    ret

    .size   base64_decode, . - base64_decode

// ===== Data tables =====
    .section .rodata

.Lb64_table:
    .ascii  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

.Lb64_decode_table:
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  // 0x00-0x07
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  // 0x08-0x0F
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  // 0x10-0x17
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  // 0x18-0x1F
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  // 0x20-0x27
    .byte 0xFF,0xFF,0xFF,62,  0xFF,0xFF,0xFF,63    // 0x28-0x2F (+, /)
    .byte 52,  53,  54,  55,  56,  57,  58,  59    // '0'-'7'
    .byte 60,  61,  0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  // '8','9'
    .byte 0xFF,0,   1,   2,   3,   4,   5,   6    // @,A-G
    .byte 7,   8,   9,   10,  11,  12,  13,  14   // H-O
    .byte 15,  16,  17,  18,  19,  20,  21,  22   // P-W
    .byte 23,  24,  25,  0xFF,0xFF,0xFF,0xFF,0xFF  // X-Z
    .byte 0xFF,26,  27,  28,  29,  30,  31,  32   // `,a-g
    .byte 33,  34,  35,  36,  37,  38,  39,  40   // h-o
    .byte 41,  42,  43,  44,  45,  46,  47,  48   // p-w
    .byte 49,  50,  51,  0xFF,0xFF,0xFF,0xFF,0xFF  // x-z
    .fill  128, 1, 0xFF                             // 0x80-0xFF
