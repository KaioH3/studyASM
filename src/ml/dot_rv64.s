# Scalar dot product — RISC-V 64 (GAS)
# int32_t dot_i8(const int8_t *a, const uint8_t *b, size_t len)
#   a0 = a (signed int8)
#   a1 = b (unsigned uint8)
#   a2 = len
#   returns sum of a[i]*b[i] in a0

    .text
    .global dot_i8
    .type   dot_i8, @function

dot_i8:
    li      t0, 0                   # accumulator = 0
    beqz    a2, .Ldone              # if len == 0, return 0

.Lloop:
    lb      t1, 0(a0)              # load signed byte from a
    lbu     t2, 0(a1)              # load unsigned byte from b
    mul     t3, t1, t2             # signed × unsigned product
    add     t0, t0, t3             # accumulate
    addi    a0, a0, 1              # a++
    addi    a1, a1, 1              # b++
    addi    a2, a2, -1             # len--
    bnez    a2, .Lloop

.Ldone:
    sext.w  a0, t0                  # sign-extend result to int32 in a0
    ret

    .size   dot_i8, . - dot_i8
