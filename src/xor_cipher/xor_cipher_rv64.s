# XOR cipher — RISC-V 64 (GAS)
# void xor_cipher(uint8_t *data, size_t len, const uint8_t *key, size_t key_len)
#   a0 = data
#   a1 = len
#   a2 = key
#   a3 = key_len

    .text
    .global xor_cipher
    .type   xor_cipher, @function

xor_cipher:
    beqz    a1, .Ldone              # if len == 0, return
    beqz    a3, .Ldone              # if key_len == 0, return

    li      t0, 0                   # key index = 0

.Lloop:
    lbu     t1, 0(a0)              # data byte
    add     t2, a2, t0             # &key[key_idx]
    lbu     t3, 0(t2)              # key byte
    xor     t1, t1, t3             # data ^= key
    sb      t1, 0(a0)              # store back
    addi    a0, a0, 1              # data++

    addi    t0, t0, 1              # key_idx++
    bne     t0, a3, .Lno_reset     # if key_idx != key_len, skip
    li      t0, 0                   # reset key_idx
.Lno_reset:
    addi    a1, a1, -1             # len--
    bnez    a1, .Lloop

.Ldone:
    ret

    .size   xor_cipher, . - xor_cipher
