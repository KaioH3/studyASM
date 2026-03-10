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
    lb      t0, 0(a0)              # load signed byte
    bge     t0, zero, .Lpositive   # skip if >= 0
    sb      zero, 0(a0)            # store 0
    j       .Lnext
.Lpositive:
    # already positive, no change needed
.Lnext:
    addi    a0, a0, 1
    addi    a1, a1, -1
    bnez    a1, .Lloop

.Ldone:
    ret

    .size   relu_i8, . - relu_i8
