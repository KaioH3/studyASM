# Base64 encode/decode (RFC 4648) — RISC-V 64 (GAS)
#
# size_t  base64_encode(const uint8_t *data, size_t len, char *out)
# ssize_t base64_decode(const char *b64, size_t len, uint8_t *out)

    .text

# ===== base64_encode =====
    .global base64_encode
    .type   base64_encode, @function

base64_encode:
    addi    sp, sp, -48
    sd      ra, 40(sp)
    sd      s0, 32(sp)
    sd      s1, 24(sp)
    sd      s2, 16(sp)
    sd      s3, 8(sp)

    mv      s0, a2                  # s0 = out pointer
    la      s1, .Lb64_table         # s1 = table
    li      s2, 0                   # output count
    # a0 = data, a1 = len

.Lencode_3:
    li      t0, 3
    blt     a1, t0, .Lencode_remainder

    lbu     t0, 0(a0)
    lbu     t1, 1(a0)
    lbu     t2, 2(a0)
    addi    a0, a0, 3
    addi    a1, a1, -3

    # Combine 3 bytes → 24-bit
    slli    t0, t0, 16
    slli    t1, t1, 8
    or      t0, t0, t1
    or      t0, t0, t2

    # Extract 4 x 6-bit indices
    srli    t1, t0, 18
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 0(s0)

    srli    t1, t0, 12
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 1(s0)

    srli    t1, t0, 6
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 2(s0)

    andi    t1, t0, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 3(s0)

    addi    s0, s0, 4
    addi    s2, s2, 4
    j       .Lencode_3

.Lencode_remainder:
    beqz    a1, .Lencode_done

    li      t0, 1
    beq     a1, t0, .Lencode_1byte

    # 2 bytes remaining
    lbu     t0, 0(a0)
    lbu     t1, 1(a0)
    slli    t0, t0, 16
    slli    t1, t1, 8
    or      t0, t0, t1

    srli    t1, t0, 18
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 0(s0)

    srli    t1, t0, 12
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 1(s0)

    srli    t1, t0, 6
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 2(s0)

    li      t1, '='
    sb      t1, 3(s0)

    addi    s2, s2, 4
    j       .Lencode_done

.Lencode_1byte:
    lbu     t0, 0(a0)
    slli    t0, t0, 16

    srli    t1, t0, 18
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 0(s0)

    srli    t1, t0, 12
    andi    t1, t1, 0x3F
    add     t1, s1, t1
    lbu     t1, 0(t1)
    sb      t1, 1(s0)

    li      t1, '='
    sb      t1, 2(s0)
    sb      t1, 3(s0)

    addi    s2, s2, 4

.Lencode_done:
    mv      a0, s2
    ld      ra, 40(sp)
    ld      s0, 32(sp)
    ld      s1, 24(sp)
    ld      s2, 16(sp)
    ld      s3, 8(sp)
    addi    sp, sp, 48
    ret

    .size   base64_encode, . - base64_encode

# ===== base64_decode =====
    .global base64_decode
    .type   base64_decode, @function

base64_decode:
    addi    sp, sp, -48
    sd      ra, 40(sp)
    sd      s0, 32(sp)
    sd      s1, 24(sp)
    sd      s2, 16(sp)
    sd      s3, 8(sp)

    mv      s0, a2                  # s0 = out pointer
    la      s1, .Lb64_decode_table
    li      s2, 0                   # output count

    beqz    a1, .Ldecode_done

.Ldecode_4:
    li      t0, 4
    blt     a1, t0, .Ldecode_error

    # Char 0
    lbu     t0, 0(a0)
    add     t1, s1, t0
    lbu     t0, 0(t1)
    li      t1, 0xFF
    beq     t0, t1, .Ldecode_error

    # Char 1
    lbu     t2, 1(a0)
    add     t3, s1, t2
    lbu     t2, 0(t3)
    beq     t2, t1, .Ldecode_error

    slli    t0, t0, 6
    or      s3, t0, t2             # val0<<6 | val1

    # Char 2
    lbu     t0, 2(a0)
    li      t1, '='
    beq     t0, t1, .Ldecode_pad2

    add     t2, s1, t0
    lbu     t0, 0(t2)
    li      t1, 0xFF
    beq     t0, t1, .Ldecode_error
    slli    s3, s3, 6
    or      s3, s3, t0

    # Char 3
    lbu     t0, 3(a0)
    li      t1, '='
    beq     t0, t1, .Ldecode_pad1

    add     t2, s1, t0
    lbu     t0, 0(t2)
    li      t1, 0xFF
    beq     t0, t1, .Ldecode_error
    slli    s3, s3, 6
    or      s3, s3, t0

    # Output 3 bytes
    srli    t0, s3, 16
    sb      t0, 0(s0)
    srli    t0, s3, 8
    sb      t0, 1(s0)
    sb      s3, 2(s0)

    addi    s0, s0, 3
    addi    s2, s2, 3
    addi    a0, a0, 4
    addi    a1, a1, -4
    bnez    a1, .Ldecode_4
    j       .Ldecode_done

.Ldecode_pad1:
    # 4th is '=' → output 2 bytes
    srli    t0, s3, 10
    sb      t0, 0(s0)
    srli    t0, s3, 2
    sb      t0, 1(s0)
    addi    s2, s2, 2
    j       .Ldecode_done

.Ldecode_pad2:
    # 3rd,4th are '=' → output 1 byte
    srli    t0, s3, 4
    sb      t0, 0(s0)
    addi    s2, s2, 1
    j       .Ldecode_done

.Ldecode_done:
    mv      a0, s2
    ld      ra, 40(sp)
    ld      s0, 32(sp)
    ld      s1, 24(sp)
    ld      s2, 16(sp)
    ld      s3, 8(sp)
    addi    sp, sp, 48
    ret

.Ldecode_error:
    li      a0, -1
    ld      ra, 40(sp)
    ld      s0, 32(sp)
    ld      s1, 24(sp)
    ld      s2, 16(sp)
    ld      s3, 8(sp)
    addi    sp, sp, 48
    ret

    .size   base64_decode, . - base64_decode

# ===== Data tables =====
    .section .rodata

.Lb64_table:
    .ascii  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

.Lb64_decode_table:
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  # 0x00-0x07
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  # 0x08-0x0F
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  # 0x10-0x17
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  # 0x18-0x1F
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  # 0x20-0x27
    .byte 0xFF,0xFF,0xFF,62,  0xFF,0xFF,0xFF,63    # 0x28-0x2F
    .byte 52,  53,  54,  55,  56,  57,  58,  59    # '0'-'7'
    .byte 60,  61,  0xFF,0xFF,0xFF,0xFF,0xFF,0xFF  # '8','9'
    .byte 0xFF,0,   1,   2,   3,   4,   5,   6    # @,A-G
    .byte 7,   8,   9,   10,  11,  12,  13,  14   # H-O
    .byte 15,  16,  17,  18,  19,  20,  21,  22   # P-W
    .byte 23,  24,  25,  0xFF,0xFF,0xFF,0xFF,0xFF  # X-Z
    .byte 0xFF,26,  27,  28,  29,  30,  31,  32   # `,a-g
    .byte 33,  34,  35,  36,  37,  38,  39,  40   # h-o
    .byte 41,  42,  43,  44,  45,  46,  47,  48   # p-w
    .byte 49,  50,  51,  0xFF,0xFF,0xFF,0xFF,0xFF  # x-z
    .fill  128, 1, 0xFF                             # 0x80-0xFF
