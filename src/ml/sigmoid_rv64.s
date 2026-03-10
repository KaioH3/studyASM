# Sigmoid activation (scalar) — RISC-V 64 (GAS)
# void sigmoid_f32(float *data, size_t len)
#   a0 = data (float32, in-place)
#   a1 = len
#
# Computes: data[i] = 1 / (1 + exp(-data[i]))
# Polynomial exp approximation (degree 5, Horner form).
# Uses F extension for scalar float operations.

    .text
    .global sigmoid_f32
    .type   sigmoid_f32, @function

sigmoid_f32:
    beqz    a1, .Ldone

    # Save callee-saved float register
    addi    sp, sp, -8
    fsd     fs0, 0(sp)

    # Load 1.0 into fs0 (most-used constant)
    la      t0, .Lone
    flw     fs0, 0(t0)

    # Base pointer for constants
    la      t6, .Lconsts

.Lloop:
    flw     ft0, 0(a0)             # x
    fneg.s  ft0, ft0               # z = -x

    # Clamp z to [-88, 88]
    flw     ft7, 28(t6)            # -88.0
    fmax.s  ft0, ft0, ft7
    flw     ft7, 24(t6)            # 88.0
    fmin.s  ft0, ft0, ft7

    # n = round(z * log2(e))
    flw     ft7, 0(t6)             # log2(e)
    fmul.s  ft1, ft0, ft7
    fcvt.w.s t0, ft1, rne          # float → int, round nearest
    fcvt.s.w ft1, t0               # back to float (n)

    # r = z - n * ln(2)
    flw     ft7, 4(t6)             # ln(2)
    fmul.s  ft2, ft1, ft7
    fsub.s  ft0, ft0, ft2          # r

    # Horner polynomial: exp(r)
    flw     ft3, 8(t6)             # c5 = 1/120
    fmul.s  ft3, ft3, ft0
    flw     ft7, 12(t6)            # c4
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft0
    flw     ft7, 16(t6)            # c3
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft0
    flw     ft7, 20(t6)            # c2
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft0
    fadd.s  ft3, ft3, fs0          # + 1.0
    fmul.s  ft3, ft3, ft0
    fadd.s  ft3, ft3, fs0          # exp(r)

    # 2^n: construct float from exponent bits
    addi    t0, t0, 127            # n + bias
    slli    t0, t0, 23             # shift to exponent field
    fmv.w.x ft4, t0               # int bits → float register
    fmul.s  ft3, ft3, ft4         # exp(z) = exp(r) * 2^n

    # sigmoid = 1 / (1 + exp(z))
    fadd.s  ft3, ft3, fs0
    fdiv.s  ft3, fs0, ft3

    fsw     ft3, 0(a0)
    addi    a0, a0, 4
    addi    a1, a1, -1
    bnez    a1, .Lloop

    fld     fs0, 0(sp)
    addi    sp, sp, 8
.Ldone:
    ret
    .size   sigmoid_f32, . - sigmoid_f32

    .section .rodata
    .align 4
.Lconsts:
    .float 1.44269504089           # log2(e)     offset 0
    .float 0.693147180559945       # ln(2)       offset 4
    .float 0.00833333333333        # c5 = 1/120  offset 8
    .float 0.04166666666667        # c4 = 1/24   offset 12
    .float 0.16666666666667        # c3 = 1/6    offset 16
    .float 0.5                     # c2 = 1/2    offset 20
    .float 88.0                    # clamp_hi    offset 24
    .float -88.0                   # clamp_lo    offset 28
.Lone:
    .float 1.0
