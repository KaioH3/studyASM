# Softmax (scalar) — RISC-V 64 (GAS)
# void softmax_f32(const float *input, float *output, size_t len)
#   a0 = input, a1 = output, a2 = len
# Numerically stable 3-pass softmax.

    .text
    .global softmax_f32
    .type   softmax_f32, @function

softmax_f32:
    beqz    a2, .Ldone

    addi    sp, sp, -32
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    fsd     fs0, 24(sp)

    mv      s0, a0                  # input
    mv      s1, a1                  # output
    mv      s2, a2                  # len

    la      t0, .Lone
    flw     fs0, 0(t0)

    # ===== Pass 1: Find max =====
    flw     ft0, 0(s0)             # max = input[0]
    li      t1, 1
    bge     t1, s2, .Lmax_done

.Lmax_loop:
    slli    t2, t1, 2
    add     t2, s0, t2
    flw     ft1, 0(t2)
    fmax.s  ft0, ft0, ft1
    addi    t1, t1, 1
    blt     t1, s2, .Lmax_loop

.Lmax_done:
    # ft0 = max

    # ===== Pass 2: exp(x - max) and sum =====
    la      t6, .Lconsts
    fcvt.s.w ft5, zero              # sum = 0.0
    li      t1, 0

.Lexp_loop:
    bge     t1, s2, .Lexp_done
    slli    t2, t1, 2
    add     t3, s0, t2
    flw     ft1, 0(t3)
    fsub.s  ft1, ft1, ft0           # x - max

    # Clamp
    flw     ft7, 28(t6)
    fmax.s  ft1, ft1, ft7

    # exp(x - max) via polynomial
    flw     ft7, 0(t6)             # log2e
    fmul.s  ft2, ft1, ft7
    fcvt.w.s t4, ft2, rne
    fcvt.s.w ft2, t4                # n
    flw     ft7, 4(t6)             # ln2
    fmul.s  ft3, ft2, ft7
    fsub.s  ft1, ft1, ft3           # r

    flw     ft3, 8(t6)             # c5
    fmul.s  ft3, ft3, ft1
    flw     ft7, 12(t6)
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft1
    flw     ft7, 16(t6)
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft1
    flw     ft7, 20(t6)
    fadd.s  ft3, ft3, ft7
    fmul.s  ft3, ft3, ft1
    fadd.s  ft3, ft3, fs0
    fmul.s  ft3, ft3, ft1
    fadd.s  ft3, ft3, fs0           # exp(r)

    addi    t4, t4, 127
    slli    t4, t4, 23
    fmv.w.x ft4, t4
    fmul.s  ft3, ft3, ft4           # exp(x - max)

    add     t3, s1, t2
    fsw     ft3, 0(t3)              # output[i] = exp(x-max)
    fadd.s  ft5, ft5, ft3           # sum += exp(x-max)

    addi    t1, t1, 1
    j       .Lexp_loop

.Lexp_done:
    # ===== Pass 3: Normalize =====
    li      t1, 0
.Lnorm_loop:
    bge     t1, s2, .Lnorm_done
    slli    t2, t1, 2
    add     t3, s1, t2
    flw     ft1, 0(t3)
    fdiv.s  ft1, ft1, ft5
    fsw     ft1, 0(t3)
    addi    t1, t1, 1
    j       .Lnorm_loop

.Lnorm_done:
    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    fld     fs0, 24(sp)
    addi    sp, sp, 32
.Ldone:
    ret
    .size   softmax_f32, . - softmax_f32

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
.Lone:
    .float 1.0
