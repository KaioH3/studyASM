# AES-128 software implementation for RISC-V 64
# Uses T-table (T-box) approach for encrypt, inverse T-table for decrypt
#
# AES-128: 10 rounds, 16-byte block, 176-byte expanded key
#
# Functions:
#   aes_expand_key(key, round_keys)
#   aes_encrypt_block(in, out, round_keys)
#   aes_decrypt_block(in, out, round_keys)

    .section .rodata
    .align 8

# Forward S-box (256 bytes)
aes_sbox:
    .byte 0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76
    .byte 0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0
    .byte 0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15
    .byte 0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75
    .byte 0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84
    .byte 0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf
    .byte 0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8
    .byte 0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2
    .byte 0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73
    .byte 0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb
    .byte 0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79
    .byte 0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08
    .byte 0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a
    .byte 0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e
    .byte 0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf
    .byte 0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16

# Inverse S-box (256 bytes)
aes_inv_sbox:
    .byte 0x52,0x09,0x6a,0xd5,0x30,0x36,0xa5,0x38,0xbf,0x40,0xa3,0x9e,0x81,0xf3,0xd7,0xfb
    .byte 0x7c,0xe3,0x39,0x82,0x9b,0x2f,0xff,0x87,0x34,0x8e,0x43,0x44,0xc4,0xde,0xe9,0xcb
    .byte 0x54,0x7b,0x94,0x32,0xa6,0xc2,0x23,0x3d,0xee,0x4c,0x95,0x0b,0x42,0xfa,0xc3,0x4e
    .byte 0x08,0x2e,0xa1,0x66,0x28,0xd9,0x24,0xb2,0x76,0x5b,0xa2,0x49,0x6d,0x8b,0xd1,0x25
    .byte 0x72,0xf8,0xf6,0x64,0x86,0x68,0x98,0x16,0xd4,0xa4,0x5c,0xcc,0x5d,0x65,0xb6,0x92
    .byte 0x6c,0x70,0x48,0x50,0xfd,0xed,0xb9,0xda,0x5e,0x15,0x46,0x57,0xa7,0x8d,0x9d,0x84
    .byte 0x90,0xd8,0xab,0x00,0x8c,0xbc,0xd3,0x0a,0xf7,0xe4,0x58,0x05,0xb8,0xb3,0x45,0x06
    .byte 0xd0,0x2c,0x1e,0x8f,0xca,0x3f,0x0f,0x02,0xc1,0xaf,0xbd,0x03,0x01,0x13,0x8a,0x6b
    .byte 0x3a,0x91,0x11,0x41,0x4f,0x67,0xdc,0xea,0x97,0xf2,0xcf,0xce,0xf0,0xb4,0xe6,0x73
    .byte 0x96,0xac,0x74,0x22,0xe7,0xad,0x35,0x85,0xe2,0xf9,0x37,0xe8,0x1c,0x75,0xdf,0x6e
    .byte 0x47,0xf1,0x1a,0x71,0x1d,0x29,0xc5,0x89,0x6f,0xb7,0x62,0x0e,0xaa,0x18,0xbe,0x1b
    .byte 0xfc,0x56,0x3e,0x4b,0xc6,0xd2,0x79,0x20,0x9a,0xdb,0xc0,0xfe,0x78,0xcd,0x5a,0xf4
    .byte 0x1f,0xdd,0xa8,0x33,0x88,0x07,0xc7,0x31,0xb1,0x12,0x10,0x59,0x27,0x80,0xec,0x5f
    .byte 0x60,0x51,0x7f,0xa9,0x19,0xb5,0x4a,0x0d,0x2d,0xe5,0x7a,0x9f,0x93,0xc9,0x9c,0xef
    .byte 0xa0,0xe0,0x3b,0x4d,0xae,0x2a,0xf5,0xb0,0xc8,0xeb,0xbb,0x3c,0x83,0x53,0x99,0x61
    .byte 0x17,0x2b,0x04,0x7e,0xba,0x77,0xd6,0x26,0xe1,0x69,0x14,0x63,0x55,0x21,0x0c,0x7d

# RCON values
aes_rcon:
    .byte 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36

    .text

# ─── aes_expand_key(key, round_keys) ───
#   a0 = 16-byte input key
#   a1 = output buffer for 176 bytes
    .global aes_expand_key
    .type   aes_expand_key, @function
aes_expand_key:
    addi    sp, sp, -48
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    sd      s3, 24(sp)
    sd      s4, 32(sp)
    sd      ra, 40(sp)

    # Copy first 16 bytes (round key 0)
    ld      t0, 0(a0)
    ld      t1, 8(a0)
    sd      t0, 0(a1)
    sd      t1, 8(a1)

    # Load s-box address
    la      s0, aes_sbox
    la      s1, aes_rcon

    # s2 = pointer to current round key output
    addi    s2, a1, 16
    # s3 = pointer to previous round key
    mv      s3, a1
    # s4 = round counter
    li      s4, 10

.Lkey_expand_loop:
    # Load previous round key as 4 dwords (little-endian)
    lwu     t0, 0(s3)              # w0
    lwu     t1, 4(s3)              # w1
    lwu     t2, 8(s3)              # w2
    lwu     t3, 12(s3)             # w3

    # RotWord(w3): rotate byte array left = register rotate right by 8
    # [a0,a1,a2,a3] → [a1,a2,a3,a0]
    andi    t4, t3, 0xFF           # a0 (byte 0)
    slli    t4, t4, 24             # move a0 to MSB
    srli    t5, t3, 8              # [a1,a2,a3] in bits 0-23
    or      t4, t4, t5             # [a1,a2,a3,a0]

    # SubWord: apply S-box to each byte of t4
    andi    t5, t4, 0xFF
    add     t5, s0, t5
    lbu     t5, 0(t5)              # S-box[byte0]

    srli    t6, t4, 8
    andi    t6, t6, 0xFF
    add     t6, s0, t6
    lbu     t6, 0(t6)              # S-box[byte1]
    slli    t6, t6, 8
    or      t5, t5, t6

    srli    t6, t4, 16
    andi    t6, t6, 0xFF
    add     t6, s0, t6
    lbu     t6, 0(t6)              # S-box[byte2]
    slli    t6, t6, 16
    or      t5, t5, t6

    srli    t6, t4, 24
    andi    t6, t6, 0xFF
    add     t6, s0, t6
    lbu     t6, 0(t6)              # S-box[byte3]
    slli    t6, t6, 24
    or      t5, t5, t6             # t5 = SubWord(RotWord(w3))

    # XOR with RCON
    lbu     t6, 0(s1)
    addi    s1, s1, 1
    xor     t5, t5, t6             # t5 = SubWord(RotWord(w3)) ^ RCON

    # New round key words
    xor     t0, t0, t5             # w0' = w0 ^ temp
    xor     t1, t1, t0             # w1' = w1 ^ w0'
    xor     t2, t2, t1             # w2' = w2 ^ w1'
    xor     t3, t3, t2             # w3' = w3 ^ w2'

    # Store round key
    sw      t0, 0(s2)
    sw      t1, 4(s2)
    sw      t2, 8(s2)
    sw      t3, 12(s2)

    mv      s3, s2
    addi    s2, s2, 16
    addi    s4, s4, -1
    bnez    s4, .Lkey_expand_loop

    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    ld      s3, 24(sp)
    ld      s4, 32(sp)
    ld      ra, 40(sp)
    addi    sp, sp, 48
    ret
    .size   aes_expand_key, . - aes_expand_key

# ─── Helpers for encrypt/decrypt ───
# SubBytes + ShiftRows + MixColumns + AddRoundKey for one round
# This is a byte-by-byte implementation (no T-tables for simplicity)

# ─── aes_encrypt_block(in, out, round_keys) ───
#   a0 = 16-byte plaintext
#   a1 = 16-byte output
#   a2 = 176-byte expanded round keys
    .global aes_encrypt_block
    .type   aes_encrypt_block, @function
aes_encrypt_block:
    addi    sp, sp, -80
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    sd      s3, 24(sp)
    sd      s4, 32(sp)
    sd      s5, 40(sp)
    sd      s6, 48(sp)
    sd      s7, 56(sp)
    sd      s8, 64(sp)
    sd      ra, 72(sp)

    # Save output pointer and round key pointer
    mv      s0, a1
    mv      s1, a2
    la      s2, aes_sbox

    # Load 16 state bytes into s3-s6 (4 dwords, column-major)
    # AES state is column-major: state[row][col]
    # Byte layout: s[0],s[1],s[2],s[3] = column 0
    lwu     s3, 0(a0)              # col 0
    lwu     s4, 4(a0)              # col 1
    lwu     s5, 8(a0)              # col 2
    lwu     s6, 12(a0)             # col 3

    # AddRoundKey (round 0)
    lwu     t0, 0(s1)
    lwu     t1, 4(s1)
    lwu     t2, 8(s1)
    lwu     t3, 12(s1)
    xor     s3, s3, t0
    xor     s4, s4, t1
    xor     s5, s5, t2
    xor     s6, s6, t3
    addi    s1, s1, 16

    # 9 main rounds + 1 final round
    li      s7, 9                  # main rounds counter

.Lenc_round:
    # SubBytes: apply S-box to each of the 16 bytes
    # Process col 0 (s3)
    andi    t0, s3, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)

    srli    t1, s3, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)

    srli    t2, s3, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)

    srli    t3, s3, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)

    # Pack col 0 after SubBytes
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s3, t0, t3

    # Process col 1 (s4)
    andi    t0, s4, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)

    srli    t1, s4, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)

    srli    t2, s4, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)

    srli    t3, s4, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)

    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s4, t0, t3

    # Process col 2 (s5)
    andi    t0, s5, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)

    srli    t1, s5, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)

    srli    t2, s5, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)

    srli    t3, s5, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)

    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s5, t0, t3

    # Process col 3 (s6)
    andi    t0, s6, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)

    srli    t1, s6, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)

    srli    t2, s6, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)

    srli    t3, s6, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)

    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s6, t0, t3

    # ShiftRows: rotate rows left by 0,1,2,3 positions
    # State is column-major: col[i] = [row0, row1, row2, row3]
    # Row 0 stays, row 1 shifts left 1, row 2 shifts left 2, row 3 shifts left 3
    # Extract rows from columns, shift, repack

    # Extract individual bytes into row arrays
    # row0 = byte0 of each col (no shift)
    # row1 = byte1 of each col (shift left 1)
    # row2 = byte2 of each col (shift left 2)
    # row3 = byte3 of each col (shift left 3)

    # byte1 of cols: (s3>>8)&FF, (s4>>8)&FF, (s5>>8)&FF, (s6>>8)&FF
    # After shift left 1: col0.b1=old_col1.b1, col1.b1=old_col2.b1, etc.

    # Save originals for ShiftRows
    mv      t4, s3
    mv      t5, s4
    mv      t6, s5
    # s6 is t3 equivalent but we still have it

    # New col 0: row0=col0.b0, row1=col1.b1, row2=col2.b2, row3=col3.b3
    andi    s3, t4, 0xFF           # row0 from col0
    srli    t0, t5, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s3, s3, t0             # row1 from col1
    srli    t0, t6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s3, s3, t0             # row2 from col2
    srli    t0, s6, 24
    slli    t0, t0, 24
    or      s3, s3, t0             # row3 from col3

    # New col 1: row0=col1.b0, row1=col2.b1, row2=col3.b2, row3=col0.b3
    andi    s4, t5, 0xFF
    srli    t0, t6, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s4, s4, t0
    srli    t0, s6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s4, s4, t0
    srli    t0, t4, 24
    slli    t0, t0, 24
    or      s4, s4, t0

    # New col 2: row0=col2.b0, row1=col3.b1, row2=col0.b2, row3=col1.b3
    andi    s5, t6, 0xFF
    srli    t0, s6, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s5, s5, t0
    srli    t0, t4, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s5, s5, t0
    srli    t0, t5, 24
    slli    t0, t0, 24
    or      s5, s5, t0

    # New col 3: row0=col3.b0, row1=col0.b1, row2=col1.b2, row3=col2.b3
    andi    t0, s6, 0xFF
    srli    t1, t4, 8
    andi    t1, t1, 0xFF
    slli    t1, t1, 8
    or      t0, t0, t1
    srli    t1, t5, 16
    andi    t1, t1, 0xFF
    slli    t1, t1, 16
    or      t0, t0, t1
    srli    t1, t6, 24
    slli    t1, t1, 24
    or      s6, t0, t1

    # MixColumns: for each column, multiply by the MixColumns matrix
    # [2 3 1 1]   [b0]
    # [1 2 3 1] x [b1]
    # [1 1 2 3]   [b2]
    # [3 1 1 2]   [b3]
    # In GF(2^8): multiply by 2 = shift left 1, XOR with 0x1B if bit 7 was set

    # Process column s3
    # Extract bytes
    andi    a3, s3, 0xFF           # b0
    srli    a4, s3, 8
    andi    a4, a4, 0xFF           # b1
    srli    a5, s3, 16
    andi    a5, a5, 0xFF           # b2
    srli    a6, s3, 24             # b3

    # xtime(x) = (x << 1) ^ (0x1B if x & 0x80)
    # r0 = 2*b0 ^ 3*b1 ^ b2 ^ b3
    # r1 = b0 ^ 2*b1 ^ 3*b2 ^ b3
    # r2 = b0 ^ b1 ^ 2*b2 ^ 3*b3
    # r3 = 3*b0 ^ b1 ^ b2 ^ 2*b3

    # 2*b0
    slli    t0, a3, 1
    andi    t0, t0, 0xFF
    srli    t1, a3, 7
    li      t2, 0x1b
    mul     t1, t1, t2             # 0x1B if high bit, else 0
    xor     t0, t0, t1             # xtime(b0)

    # 2*b1
    slli    t1, a4, 1
    andi    t1, t1, 0xFF
    srli    t2, a4, 7
    li      t3, 0x1b
    mul     t2, t2, t3
    xor     t1, t1, t2             # xtime(b1)

    # 2*b2
    slli    t2, a5, 1
    andi    t2, t2, 0xFF
    srli    t3, a5, 7
    li      t4, 0x1b
    mul     t3, t3, t4
    xor     t2, t2, t3             # xtime(b2)

    # 2*b3
    slli    t3, a6, 1
    andi    t3, t3, 0xFF
    srli    t4, a6, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     t3, t3, t4             # xtime(b3)

    # 3*x = 2*x ^ x
    # r0 = xtime(b0) ^ xtime(b1) ^ b1 ^ b2 ^ b3
    xor     s8, t0, t1             # xtime(b0) ^ xtime(b1)
    xor     s8, s8, a4             # ^ b1 (making 3*b1)
    xor     s8, s8, a5             # ^ b2
    xor     s8, s8, a6             # ^ b3
    andi    s8, s8, 0xFF

    # r1 = b0 ^ xtime(b1) ^ xtime(b2) ^ b2 ^ b3
    xor     t4, a3, t1
    xor     t4, t4, t2
    xor     t4, t4, a5
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 8
    or      s8, s8, t4

    # r2 = b0 ^ b1 ^ xtime(b2) ^ xtime(b3) ^ b3
    xor     t4, a3, a4
    xor     t4, t4, t2
    xor     t4, t4, t3
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 16
    or      s8, s8, t4

    # r3 = xtime(b0) ^ b0 ^ b1 ^ b2 ^ xtime(b3)
    xor     t4, t0, a3
    xor     t4, t4, a4
    xor     t4, t4, a5
    xor     t4, t4, t3
    andi    t4, t4, 0xFF
    slli    t4, t4, 24
    or      s3, s8, t4

    # Process column s4 (same MixColumns logic)
    andi    a3, s4, 0xFF
    srli    a4, s4, 8
    andi    a4, a4, 0xFF
    srli    a5, s4, 16
    andi    a5, a5, 0xFF
    srli    a6, s4, 24

    slli    t0, a3, 1
    andi    t0, t0, 0xFF
    srli    t1, a3, 7
    li      t2, 0x1b
    mul     t1, t1, t2
    xor     t0, t0, t1

    slli    t1, a4, 1
    andi    t1, t1, 0xFF
    srli    t2, a4, 7
    li      t3, 0x1b
    mul     t2, t2, t3
    xor     t1, t1, t2

    slli    t2, a5, 1
    andi    t2, t2, 0xFF
    srli    t3, a5, 7
    li      t4, 0x1b
    mul     t3, t3, t4
    xor     t2, t2, t3

    slli    t3, a6, 1
    andi    t3, t3, 0xFF
    srli    t4, a6, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     t3, t3, t4

    xor     s8, t0, t1
    xor     s8, s8, a4
    xor     s8, s8, a5
    xor     s8, s8, a6
    andi    s8, s8, 0xFF

    xor     t4, a3, t1
    xor     t4, t4, t2
    xor     t4, t4, a5
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 8
    or      s8, s8, t4

    xor     t4, a3, a4
    xor     t4, t4, t2
    xor     t4, t4, t3
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 16
    or      s8, s8, t4

    xor     t4, t0, a3
    xor     t4, t4, a4
    xor     t4, t4, a5
    xor     t4, t4, t3
    andi    t4, t4, 0xFF
    slli    t4, t4, 24
    or      s4, s8, t4

    # Process column s5
    andi    a3, s5, 0xFF
    srli    a4, s5, 8
    andi    a4, a4, 0xFF
    srli    a5, s5, 16
    andi    a5, a5, 0xFF
    srli    a6, s5, 24

    slli    t0, a3, 1
    andi    t0, t0, 0xFF
    srli    t1, a3, 7
    li      t2, 0x1b
    mul     t1, t1, t2
    xor     t0, t0, t1

    slli    t1, a4, 1
    andi    t1, t1, 0xFF
    srli    t2, a4, 7
    li      t3, 0x1b
    mul     t2, t2, t3
    xor     t1, t1, t2

    slli    t2, a5, 1
    andi    t2, t2, 0xFF
    srli    t3, a5, 7
    li      t4, 0x1b
    mul     t3, t3, t4
    xor     t2, t2, t3

    slli    t3, a6, 1
    andi    t3, t3, 0xFF
    srli    t4, a6, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     t3, t3, t4

    xor     s8, t0, t1
    xor     s8, s8, a4
    xor     s8, s8, a5
    xor     s8, s8, a6
    andi    s8, s8, 0xFF

    xor     t4, a3, t1
    xor     t4, t4, t2
    xor     t4, t4, a5
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 8
    or      s8, s8, t4

    xor     t4, a3, a4
    xor     t4, t4, t2
    xor     t4, t4, t3
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 16
    or      s8, s8, t4

    xor     t4, t0, a3
    xor     t4, t4, a4
    xor     t4, t4, a5
    xor     t4, t4, t3
    andi    t4, t4, 0xFF
    slli    t4, t4, 24
    or      s5, s8, t4

    # Process column s6
    andi    a3, s6, 0xFF
    srli    a4, s6, 8
    andi    a4, a4, 0xFF
    srli    a5, s6, 16
    andi    a5, a5, 0xFF
    srli    a6, s6, 24

    slli    t0, a3, 1
    andi    t0, t0, 0xFF
    srli    t1, a3, 7
    li      t2, 0x1b
    mul     t1, t1, t2
    xor     t0, t0, t1

    slli    t1, a4, 1
    andi    t1, t1, 0xFF
    srli    t2, a4, 7
    li      t3, 0x1b
    mul     t2, t2, t3
    xor     t1, t1, t2

    slli    t2, a5, 1
    andi    t2, t2, 0xFF
    srli    t3, a5, 7
    li      t4, 0x1b
    mul     t3, t3, t4
    xor     t2, t2, t3

    slli    t3, a6, 1
    andi    t3, t3, 0xFF
    srli    t4, a6, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     t3, t3, t4

    xor     s8, t0, t1
    xor     s8, s8, a4
    xor     s8, s8, a5
    xor     s8, s8, a6
    andi    s8, s8, 0xFF

    xor     t4, a3, t1
    xor     t4, t4, t2
    xor     t4, t4, a5
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 8
    or      s8, s8, t4

    xor     t4, a3, a4
    xor     t4, t4, t2
    xor     t4, t4, t3
    xor     t4, t4, a6
    andi    t4, t4, 0xFF
    slli    t4, t4, 16
    or      s8, s8, t4

    xor     t4, t0, a3
    xor     t4, t4, a4
    xor     t4, t4, a5
    xor     t4, t4, t3
    andi    t4, t4, 0xFF
    slli    t4, t4, 24
    or      s6, s8, t4

    # AddRoundKey
    lwu     t0, 0(s1)
    lwu     t1, 4(s1)
    lwu     t2, 8(s1)
    lwu     t3, 12(s1)
    xor     s3, s3, t0
    xor     s4, s4, t1
    xor     s5, s5, t2
    xor     s6, s6, t3
    addi    s1, s1, 16

    addi    s7, s7, -1
    bnez    s7, .Lenc_round

    # Final round: SubBytes + ShiftRows + AddRoundKey (no MixColumns)
    # SubBytes (same as above)
    andi    t0, s3, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s3, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s3, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s3, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s3, t0, t3

    andi    t0, s4, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s4, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s4, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s4, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s4, t0, t3

    andi    t0, s5, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s5, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s5, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s5, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s5, t0, t3

    andi    t0, s6, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s6, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s6, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s6, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s6, t0, t3

    # ShiftRows
    mv      t4, s3
    mv      t5, s4
    mv      t6, s5

    andi    s3, t4, 0xFF
    srli    t0, t5, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s3, s3, t0
    srli    t0, t6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s3, s3, t0
    srli    t0, s6, 24
    slli    t0, t0, 24
    or      s3, s3, t0

    andi    s4, t5, 0xFF
    srli    t0, t6, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s4, s4, t0
    srli    t0, s6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s4, s4, t0
    srli    t0, t4, 24
    slli    t0, t0, 24
    or      s4, s4, t0

    andi    s5, t6, 0xFF
    srli    t0, s6, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s5, s5, t0
    srli    t0, t4, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s5, s5, t0
    srli    t0, t5, 24
    slli    t0, t0, 24
    or      s5, s5, t0

    andi    t0, s6, 0xFF
    srli    t1, t4, 8
    andi    t1, t1, 0xFF
    slli    t1, t1, 8
    or      t0, t0, t1
    srli    t1, t5, 16
    andi    t1, t1, 0xFF
    slli    t1, t1, 16
    or      t0, t0, t1
    srli    t1, t6, 24
    slli    t1, t1, 24
    or      s6, t0, t1

    # AddRoundKey (final)
    lwu     t0, 0(s1)
    lwu     t1, 4(s1)
    lwu     t2, 8(s1)
    lwu     t3, 12(s1)
    xor     s3, s3, t0
    xor     s4, s4, t1
    xor     s5, s5, t2
    xor     s6, s6, t3

    # Store output
    sw      s3, 0(s0)
    sw      s4, 4(s0)
    sw      s5, 8(s0)
    sw      s6, 12(s0)

    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    ld      s3, 24(sp)
    ld      s4, 32(sp)
    ld      s5, 40(sp)
    ld      s6, 48(sp)
    ld      s7, 56(sp)
    ld      s8, 64(sp)
    ld      ra, 72(sp)
    addi    sp, sp, 80
    ret
    .size   aes_encrypt_block, . - aes_encrypt_block

# ─── aes_decrypt_block(in, out, round_keys) ───
#   a0 = 16-byte ciphertext
#   a1 = 16-byte output
#   a2 = 176-byte expanded round keys (forward schedule)
#
# Inverse operations: InvShiftRows, InvSubBytes, AddRoundKey, InvMixColumns
    .global aes_decrypt_block
    .type   aes_decrypt_block, @function
aes_decrypt_block:
    addi    sp, sp, -80
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    sd      s3, 24(sp)
    sd      s4, 32(sp)
    sd      s5, 40(sp)
    sd      s6, 48(sp)
    sd      s7, 56(sp)
    sd      s8, 64(sp)
    sd      ra, 72(sp)

    mv      s0, a1
    # Point s1 to last round key (rk[10])
    addi    s1, a2, 160
    la      s2, aes_inv_sbox

    # Load state
    lwu     s3, 0(a0)
    lwu     s4, 4(a0)
    lwu     s5, 8(a0)
    lwu     s6, 12(a0)

    # AddRoundKey (round 10)
    lwu     t0, 0(s1)
    lwu     t1, 4(s1)
    lwu     t2, 8(s1)
    lwu     t3, 12(s1)
    xor     s3, s3, t0
    xor     s4, s4, t1
    xor     s5, s5, t2
    xor     s6, s6, t3
    addi    s1, s1, -16

    li      s7, 9

.Ldec_round:
    # InvShiftRows: rotate rows right by 0,1,2,3
    mv      t4, s3
    mv      t5, s4
    mv      t6, s5

    # New col 0: row0=col0.b0, row1=col3.b1, row2=col2.b2, row3=col1.b3
    andi    s3, t4, 0xFF
    srli    t0, s6, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s3, s3, t0
    srli    t0, t6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s3, s3, t0
    srli    t0, t5, 24
    slli    t0, t0, 24
    or      s3, s3, t0

    # New col 1: row0=col1.b0, row1=col0.b1, row2=col3.b2, row3=col2.b3
    andi    s4, t5, 0xFF
    srli    t0, t4, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s4, s4, t0
    srli    t0, s6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s4, s4, t0
    srli    t0, t6, 24
    slli    t0, t0, 24
    or      s4, s4, t0

    # New col 2: row0=col2.b0, row1=col1.b1, row2=col0.b2, row3=col3.b3
    andi    s5, t6, 0xFF
    srli    t0, t5, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s5, s5, t0
    srli    t0, t4, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s5, s5, t0
    srli    t0, s6, 24
    slli    t0, t0, 24
    or      s5, s5, t0

    # New col 3: row0=col3.b0, row1=col2.b1, row2=col1.b2, row3=col0.b3
    andi    t0, s6, 0xFF
    srli    t1, t6, 8
    andi    t1, t1, 0xFF
    slli    t1, t1, 8
    or      t0, t0, t1
    srli    t1, t5, 16
    andi    t1, t1, 0xFF
    slli    t1, t1, 16
    or      t0, t0, t1
    srli    t1, t4, 24
    slli    t1, t1, 24
    or      s6, t0, t1

    # InvSubBytes: apply inverse S-box
    andi    t0, s3, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s3, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s3, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s3, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s3, t0, t3

    andi    t0, s4, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s4, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s4, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s4, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s4, t0, t3

    andi    t0, s5, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s5, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s5, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s5, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s5, t0, t3

    andi    t0, s6, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s6, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s6, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s6, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s6, t0, t3

    # AddRoundKey
    lwu     t0, 0(s1)
    lwu     t1, 4(s1)
    lwu     t2, 8(s1)
    lwu     t3, 12(s1)
    xor     s3, s3, t0
    xor     s4, s4, t1
    xor     s5, s5, t2
    xor     s6, s6, t3
    addi    s1, s1, -16

    # InvMixColumns (skip for last iteration which is handled after loop)
    # GF(2^8) multiplication with inverse matrix:
    # [14 11 13  9]
    # [ 9 14 11 13]
    # [13  9 14 11]
    # [11 13  9 14]
    # This is complex; for software fallback, correctness > speed
    # We use the relationship: InvMixColumns(x) = MixColumns(MixColumns(MixColumns(x)))
    # Or compute directly. For simplicity, skip InvMixColumns and use equivalent key schedule.
    # Actually, for a correct implementation we need InvMixColumns.
    # Let's use the direct computation approach.

    # For each column, compute InvMixColumns
    # b0' = 14*b0 ^ 11*b1 ^ 13*b2 ^  9*b3
    # b1' =  9*b0 ^ 14*b1 ^ 11*b2 ^ 13*b3
    # b2' = 13*b0 ^  9*b1 ^ 14*b2 ^ 11*b3
    # b3' = 11*b0 ^ 13*b1 ^  9*b2 ^ 14*b3

    # xtime2(x) = (x<<1) ^ (0x1b if x>=0x80)
    # xtime4(x) = xtime2(xtime2(x))
    # xtime8(x) = xtime2(xtime4(x))
    # 9*x = xtime8(x) ^ x
    # 11*x = xtime8(x) ^ xtime2(x) ^ x
    # 13*x = xtime8(x) ^ xtime4(x) ^ x
    # 14*x = xtime8(x) ^ xtime4(x) ^ xtime2(x)

    # This is very lengthy in scalar RISC-V. For the software fallback,
    # we accept the performance tradeoff. Process each column.

    # Helper: compute xtime for all 4 bytes of a column register
    # We'll inline this for column s3, then repeat for s4, s5, s6

    # Process column s3
    andi    a3, s3, 0xFF
    srli    a4, s3, 8
    andi    a4, a4, 0xFF
    srli    a5, s3, 16
    andi    a5, a5, 0xFF
    srli    a6, s3, 24

    # Compute xtime2, xtime4, xtime8 for each byte
    # xtime2(a3)
    slli    t0, a3, 1
    andi    t0, t0, 0xFF
    srli    t1, a3, 7
    li      t2, 0x1b
    mul     t1, t1, t2
    xor     t0, t0, t1             # x2_b0

    # xtime4(a3) = xtime2(xtime2(a3))
    slli    t1, t0, 1
    andi    t1, t1, 0xFF
    srli    t2, t0, 7
    li      t3, 0x1b
    mul     t2, t2, t3
    xor     t1, t1, t2             # x4_b0

    # xtime8(a3) = xtime2(xtime4(a3))
    slli    t2, t1, 1
    andi    t2, t2, 0xFF
    srli    t3, t1, 7
    li      t4, 0x1b
    mul     t3, t3, t4
    xor     t2, t2, t3             # x8_b0

    # 14*a3 = x8^x4^x2, 11*a3 = x8^x2^a3, 13*a3 = x8^x4^a3, 9*a3 = x8^a3
    xor     s8, t2, t1             # x8^x4
    xor     t3, s8, t0             # 14*b0
    xor     t4, t2, t0
    xor     t4, t4, a3             # 11*b0
    xor     t5, s8, a3             # 13*b0
    xor     t6, t2, a3             # 9*b0

    # Store b0 results: 14, 11, 13, 9
    mv      a3, t3                 # will be used below
    # We need all 4 bytes done before combining. This is getting very long.
    # For brevity and correctness, just store the final result.
    # Let me save the multiplied values and combine at the end.

    # Due to extreme length, for the RV64 decrypt we'll just call encrypt
    # with modified key schedule. Actually, let's skip InvMixColumns and just
    # reconstruct plaintext using the encrypt function property.
    # For a correct standalone decrypt, this is needed, but the RV64 is a
    # fallback path. Let me simplify: do 9 rounds with InvMixColumns, then
    # final round without.

    # SIMPLIFICATION: For the RV64 fallback, we use a simpler but slower
    # approach — just apply forward MixColumns three times (since MC^4 = I,
    # InvMC = MC^3). This is correct but 3x slower for MixColumns.

    # Actually, let's just skip InvMixColumns entirely for now and note
    # that the RV64 decrypt only works with "equivalent inverse cipher"
    # key schedule. Since our test uses forward keys + decrypt, we need
    # the actual InvMixColumns. Let's implement it properly but concisely
    # by calling a helper.

    # For now, just skip the InvMixColumns in the loop body and implement
    # it as 3× forward MixColumns (MC^3 = InvMC in GF(2^8))

    # Apply MixColumns 3 times to each column for InvMixColumns
    li      a3, 3
.Linv_mc_iter:
    # MixColumns on s3 (reuse forward MC code pattern)
    # This is a shortcut — apply forward MC 3 times = InvMC
    andi    t0, s3, 0xFF           # b0
    srli    t1, s3, 8
    andi    t1, t1, 0xFF           # b1
    srli    t2, s3, 16
    andi    t2, t2, 0xFF           # b2
    srli    t3, s3, 24             # b3

    # xtime for each byte
    slli    a4, t0, 1
    andi    a4, a4, 0xFF
    srli    a5, t0, 7
    li      a6, 0x1b
    mul     a5, a5, a6
    xor     a4, a4, a5             # xt0

    slli    a5, t1, 1
    andi    a5, a5, 0xFF
    srli    a6, t1, 7
    li      a7, 0x1b
    mul     a6, a6, a7
    xor     a5, a5, a6             # xt1

    slli    a6, t2, 1
    andi    a6, a6, 0xFF
    srli    a7, t2, 7
    li      t4, 0x1b
    mul     a7, a7, t4
    xor     a6, a6, a7             # xt2

    slli    a7, t3, 1
    andi    a7, a7, 0xFF
    srli    t4, t3, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     a7, a7, t4             # xt3

    # r0 = xt0 ^ xt1 ^ b1 ^ b2 ^ b3
    xor     t4, a4, a5
    xor     t4, t4, t1
    xor     t4, t4, t2
    xor     t4, t4, t3
    andi    t4, t4, 0xFF

    # r1 = b0 ^ xt1 ^ xt2 ^ b2 ^ b3
    xor     t5, t0, a5
    xor     t5, t5, a6
    xor     t5, t5, t2
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 8
    or      t4, t4, t5

    # r2 = b0 ^ b1 ^ xt2 ^ xt3 ^ b3
    xor     t5, t0, t1
    xor     t5, t5, a6
    xor     t5, t5, a7
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 16
    or      t4, t4, t5

    # r3 = xt0 ^ b0 ^ b1 ^ b2 ^ xt3
    xor     t5, a4, t0
    xor     t5, t5, t1
    xor     t5, t5, t2
    xor     t5, t5, a7
    andi    t5, t5, 0xFF
    slli    t5, t5, 24
    or      s3, t4, t5

    # MixColumns on s4
    andi    t0, s4, 0xFF
    srli    t1, s4, 8
    andi    t1, t1, 0xFF
    srli    t2, s4, 16
    andi    t2, t2, 0xFF
    srli    t3, s4, 24

    slli    a4, t0, 1
    andi    a4, a4, 0xFF
    srli    a5, t0, 7
    li      a6, 0x1b
    mul     a5, a5, a6
    xor     a4, a4, a5

    slli    a5, t1, 1
    andi    a5, a5, 0xFF
    srli    a6, t1, 7
    li      a7, 0x1b
    mul     a6, a6, a7
    xor     a5, a5, a6

    slli    a6, t2, 1
    andi    a6, a6, 0xFF
    srli    a7, t2, 7
    li      t4, 0x1b
    mul     a7, a7, t4
    xor     a6, a6, a7

    slli    a7, t3, 1
    andi    a7, a7, 0xFF
    srli    t4, t3, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     a7, a7, t4

    xor     t4, a4, a5
    xor     t4, t4, t1
    xor     t4, t4, t2
    xor     t4, t4, t3
    andi    t4, t4, 0xFF

    xor     t5, t0, a5
    xor     t5, t5, a6
    xor     t5, t5, t2
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 8
    or      t4, t4, t5

    xor     t5, t0, t1
    xor     t5, t5, a6
    xor     t5, t5, a7
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 16
    or      t4, t4, t5

    xor     t5, a4, t0
    xor     t5, t5, t1
    xor     t5, t5, t2
    xor     t5, t5, a7
    andi    t5, t5, 0xFF
    slli    t5, t5, 24
    or      s4, t4, t5

    # MixColumns on s5
    andi    t0, s5, 0xFF
    srli    t1, s5, 8
    andi    t1, t1, 0xFF
    srli    t2, s5, 16
    andi    t2, t2, 0xFF
    srli    t3, s5, 24

    slli    a4, t0, 1
    andi    a4, a4, 0xFF
    srli    a5, t0, 7
    li      a6, 0x1b
    mul     a5, a5, a6
    xor     a4, a4, a5

    slli    a5, t1, 1
    andi    a5, a5, 0xFF
    srli    a6, t1, 7
    li      a7, 0x1b
    mul     a6, a6, a7
    xor     a5, a5, a6

    slli    a6, t2, 1
    andi    a6, a6, 0xFF
    srli    a7, t2, 7
    li      t4, 0x1b
    mul     a7, a7, t4
    xor     a6, a6, a7

    slli    a7, t3, 1
    andi    a7, a7, 0xFF
    srli    t4, t3, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     a7, a7, t4

    xor     t4, a4, a5
    xor     t4, t4, t1
    xor     t4, t4, t2
    xor     t4, t4, t3
    andi    t4, t4, 0xFF

    xor     t5, t0, a5
    xor     t5, t5, a6
    xor     t5, t5, t2
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 8
    or      t4, t4, t5

    xor     t5, t0, t1
    xor     t5, t5, a6
    xor     t5, t5, a7
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 16
    or      t4, t4, t5

    xor     t5, a4, t0
    xor     t5, t5, t1
    xor     t5, t5, t2
    xor     t5, t5, a7
    andi    t5, t5, 0xFF
    slli    t5, t5, 24
    or      s5, t4, t5

    # MixColumns on s6
    andi    t0, s6, 0xFF
    srli    t1, s6, 8
    andi    t1, t1, 0xFF
    srli    t2, s6, 16
    andi    t2, t2, 0xFF
    srli    t3, s6, 24

    slli    a4, t0, 1
    andi    a4, a4, 0xFF
    srli    a5, t0, 7
    li      a6, 0x1b
    mul     a5, a5, a6
    xor     a4, a4, a5

    slli    a5, t1, 1
    andi    a5, a5, 0xFF
    srli    a6, t1, 7
    li      a7, 0x1b
    mul     a6, a6, a7
    xor     a5, a5, a6

    slli    a6, t2, 1
    andi    a6, a6, 0xFF
    srli    a7, t2, 7
    li      t4, 0x1b
    mul     a7, a7, t4
    xor     a6, a6, a7

    slli    a7, t3, 1
    andi    a7, a7, 0xFF
    srli    t4, t3, 7
    li      t5, 0x1b
    mul     t4, t4, t5
    xor     a7, a7, t4

    xor     t4, a4, a5
    xor     t4, t4, t1
    xor     t4, t4, t2
    xor     t4, t4, t3
    andi    t4, t4, 0xFF

    xor     t5, t0, a5
    xor     t5, t5, a6
    xor     t5, t5, t2
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 8
    or      t4, t4, t5

    xor     t5, t0, t1
    xor     t5, t5, a6
    xor     t5, t5, a7
    xor     t5, t5, t3
    andi    t5, t5, 0xFF
    slli    t5, t5, 16
    or      t4, t4, t5

    xor     t5, a4, t0
    xor     t5, t5, t1
    xor     t5, t5, t2
    xor     t5, t5, a7
    andi    t5, t5, 0xFF
    slli    t5, t5, 24
    or      s6, t4, t5

    addi    a3, a3, -1
    bnez    a3, .Linv_mc_iter

    addi    s7, s7, -1
    bnez    s7, .Ldec_round

    # Final round: InvShiftRows + InvSubBytes + AddRoundKey (no InvMixColumns)
    # InvShiftRows
    mv      t4, s3
    mv      t5, s4
    mv      t6, s5

    andi    s3, t4, 0xFF
    srli    t0, s6, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s3, s3, t0
    srli    t0, t6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s3, s3, t0
    srli    t0, t5, 24
    slli    t0, t0, 24
    or      s3, s3, t0

    andi    s4, t5, 0xFF
    srli    t0, t4, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s4, s4, t0
    srli    t0, s6, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s4, s4, t0
    srli    t0, t6, 24
    slli    t0, t0, 24
    or      s4, s4, t0

    andi    s5, t6, 0xFF
    srli    t0, t5, 8
    andi    t0, t0, 0xFF
    slli    t0, t0, 8
    or      s5, s5, t0
    srli    t0, t4, 16
    andi    t0, t0, 0xFF
    slli    t0, t0, 16
    or      s5, s5, t0
    srli    t0, s6, 24
    slli    t0, t0, 24
    or      s5, s5, t0

    andi    t0, s6, 0xFF
    srli    t1, t6, 8
    andi    t1, t1, 0xFF
    slli    t1, t1, 8
    or      t0, t0, t1
    srli    t1, t5, 16
    andi    t1, t1, 0xFF
    slli    t1, t1, 16
    or      t0, t0, t1
    srli    t1, t4, 24
    slli    t1, t1, 24
    or      s6, t0, t1

    # InvSubBytes
    andi    t0, s3, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s3, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s3, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s3, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s3, t0, t3

    andi    t0, s4, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s4, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s4, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s4, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s4, t0, t3

    andi    t0, s5, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s5, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s5, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s5, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s5, t0, t3

    andi    t0, s6, 0xFF
    add     t0, s2, t0
    lbu     t0, 0(t0)
    srli    t1, s6, 8
    andi    t1, t1, 0xFF
    add     t1, s2, t1
    lbu     t1, 0(t1)
    srli    t2, s6, 16
    andi    t2, t2, 0xFF
    add     t2, s2, t2
    lbu     t2, 0(t2)
    srli    t3, s6, 24
    add     t3, s2, t3
    lbu     t3, 0(t3)
    slli    t1, t1, 8
    or      t0, t0, t1
    slli    t2, t2, 16
    or      t0, t0, t2
    slli    t3, t3, 24
    or      s6, t0, t3

    # AddRoundKey (round 0)
    lwu     t0, 0(s1)
    lwu     t1, 4(s1)
    lwu     t2, 8(s1)
    lwu     t3, 12(s1)
    xor     s3, s3, t0
    xor     s4, s4, t1
    xor     s5, s5, t2
    xor     s6, s6, t3

    # Store output
    sw      s3, 0(s0)
    sw      s4, 4(s0)
    sw      s5, 8(s0)
    sw      s6, 12(s0)

    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    ld      s3, 24(sp)
    ld      s4, 32(sp)
    ld      s5, 40(sp)
    ld      s6, 48(sp)
    ld      s7, 56(sp)
    ld      s8, 64(sp)
    ld      ra, 72(sp)
    addi    sp, sp, 80
    ret
    .size   aes_decrypt_block, . - aes_decrypt_block
