# ReLU activation (scalar) — RISC-V 64 (GAS)
# void relu_i8(int8_t *data, size_t len)
#   a0 = data (signed int8, in-place)
#   a1 = len
#
# max(0, x) for each signed byte

    .text
    .global relu_i8
    .type   relu_i8, @function

relu_i8:
    beqz    a1, .Ldone

.Lloop:
    lb      t0, 0(a0)              # load signed byte (sign-extended to 64-bit)
    srai    t1, t0, 63             # all-1s if negative, all-0s if positive
    not     t1, t1                 # all-0s if negative, all-1s if positive
    and     t0, t0, t1             # 0 if negative, original value if positive
    sb      t0, 0(a0)
    addi    a0, a0, 1
    addi    a1, a1, -1
    bnez    a1, .Lloop

.Ldone:
    ret

    .size   relu_i8, . - relu_i8
