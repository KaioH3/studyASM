# GELU activation (scalar) — RISC-V 64 (GAS)
# void gelu_f32(float *data, size_t len)
#   a0 = data, a1 = len
# gelu(x) = x * sigmoid(1.5957691 * (x + 0.044715*x³))

    .text
    .global gelu_f32
    .type   gelu_f32, @function

gelu_f32:
    beqz    a1, .Ldone
    addi    sp, sp, -8
    fsd     fs0, 0(sp)
    la      t0, .Lone
    flw     fs0, 0(t0)
    la      t6, .Lconsts

.Lloop:
    flw     ft6, 0(a0)             # save x

    # arg = COEFF * (x + 0.044715 * x³)
    fmul.s  ft0, ft6, ft6          # x²
    fmul.s  ft0, ft0, ft6          # x³
    flw     ft7, 32(t6)            # 0.044715
    fmul.s  ft0, ft0, ft7          # 0.044715*x³
    fadd.s  ft0, ft0, ft6          # x + 0.044715*x³
    flw     ft7, 36(t6)            # 1.5957691
    fmul.s  ft0, ft0, ft7          # arg

    fneg.s  ft0, ft0               # z = -arg

    # Clamp, range-reduce, exp
    flw     ft7, 28(t6)
    fmax.s  ft0, ft0, ft7
    flw     ft7, 24(t6)
    fmin.s  ft0, ft0, ft7
    flw     ft7, 0(t6)
    fmul.s  ft1, ft0, ft7
    fcvt.w.s t0, ft1, rne
    fcvt.s.w ft1, t0
    flw     ft7, 4(t6)
    fmul.s  ft2, ft1, ft7
    fsub.s  ft0, ft0, ft2
    flw     ft3, 8(t6)
    fmul.s  ft3, ft3, ft0
    flw     ft7, 12(t6)
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft0
    flw     ft7, 16(t6)
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft0
    flw     ft7, 20(t6)
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft0
    fadd.s  ft3, ft3, fs0
    fmul.s  ft3, ft3, ft0
    fadd.s  ft3, ft3, fs0
    addi    t0, t0, 127
    slli    t0, t0, 23
    fmv.w.x ft4, t0
    fmul.s  ft3, ft3, ft4
    fadd.s  ft3, ft3, fs0
    fdiv.s  ft3, ft6, ft3          # x / (1 + exp(-arg))
    fsw     ft3, 0(a0)
    addi    a0, a0, 4
    addi    a1, a1, -1
    bnez    a1, .Lloop

    fld     fs0, 0(sp)
    addi    sp, sp, 8
.Ldone:
    ret
    .size   gelu_f32, . - gelu_f32

    .section .rodata
    .align 4
.Lconsts:
    .float 1.44269504089           # offset 0
    .float 0.693147180559945       # offset 4
    .float 0.00833333333333        # offset 8
    .float 0.04166666666667        # offset 12
    .float 0.16666666666667        # offset 16
    .float 0.5                     # offset 20
    .float 88.0                    # offset 24
    .float -88.0                   # offset 28
    .float 0.044715                # offset 32
    .float 1.5957691216            # offset 36
.Lone:
    .float 1.0
