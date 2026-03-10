# FNV-1a 64-bit hash — RISC-V 64 (GAS)
# uint64_t fnv1a_hash(const uint8_t *data, size_t len)
#   a0 = data pointer
#   a1 = length
#   returns hash in a0

    .text
    .global fnv1a_hash
    .type   fnv1a_hash, @function

fnv1a_hash:
    # Load FNV offset basis: 0xcbf29ce484222325
    li      t0, 0xcbf29ce484222325

    beqz    a1, .Ldone              # if len == 0, return basis

    # Load FNV prime: 0x00000100000001b3
    li      t1, 0x00000100000001b3

.Lloop:
    lbu     t2, 0(a0)              # byte = *data
    xor     t0, t0, t2             # hash ^= byte
    mul     t0, t0, t1             # hash *= prime
    addi    a0, a0, 1              # data++
    addi    a1, a1, -1             # len--
    bnez    a1, .Lloop

.Ldone:
    mv      a0, t0                  # return hash
    ret

    .size   fnv1a_hash, . - fnv1a_hash
