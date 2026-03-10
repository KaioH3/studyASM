# SiLU/Swish activation (scalar) — RISC-V 64 (GAS)
# void silu_f32(float *data, size_t len)
#   a0 = data, a1 = len
# Computes: data[i] = data[i] / (1 + exp(-data[i]))

    .text
    .global silu_f32
    .type   silu_f32, @function

silu_f32:
    beqz    a1, .Ldone
    addi    sp, sp, -8
    fsd     fs0, 0(sp)
    la      t0, .Lone
    flw     fs0, 0(t0)
    la      t6, .Lconsts

.Lloop:
    flw     ft6, 0(a0)             # save x
    fneg.s  ft0, ft6               # z = -x
    flw     ft7, 28(t6)
    fmax.s  ft0, ft0, ft7
    flw     ft7, 24(t6)
    fmin.s  ft0, ft0, ft7
    flw     ft7, 0(t6)
    fmul.s  ft1, ft0, ft7
    fcvt.w.s t0, ft1, rne
    fcvt.s.w ft1, t0
    flw     ft7, 4(t6)             # ln(2)
    fnmsub.s ft0, ft1, ft7, ft0    # r = z - n*ln2
    flw     ft3, 8(t6)             # c5
    flw     ft7, 12(t6)            # c4
    fmadd.s ft3, ft3, ft0, ft7     # c5*r + c4
    flw     ft7, 16(t6)            # c3
    fmadd.s ft3, ft3, ft0, ft7
    flw     ft7, 20(t6)            # c2
    fmadd.s ft3, ft3, ft0, ft7
    fmadd.s ft3, ft3, ft0, fs0     # + 1.0
    fmadd.s ft3, ft3, ft0, fs0
    addi    t0, t0, 127
    slli    t0, t0, 23
    fmv.w.x ft4, t0
    fmul.s  ft3, ft3, ft4
    fadd.s  ft3, ft3, fs0
    fdiv.s  ft3, ft6, ft3          # x / (1 + exp(-x))
    fsw     ft3, 0(a0)
    addi    a0, a0, 4
    addi    a1, a1, -1
    bnez    a1, .Lloop

    fld     fs0, 0(sp)
    addi    sp, sp, 8
.Ldone:
    ret
    .size   silu_f32, . - silu_f32

    .section .rodata
    .align 4
.Lconsts:
    .float 1.44269504089
    .float 0.693147180559945
    .float 0.00833333333333
    .float 0.04166666666667
    .float 0.16666666666667
    .float 0.5
    .float 88.0
    .float -88.0
.Lone:
    .float 1.0
