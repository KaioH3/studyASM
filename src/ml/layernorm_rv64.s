# LayerNorm (scalar) — RISC-V 64 (GAS)
# void layernorm_f32(const float *input, float *output,
#                     const float *gamma, const float *beta,
#                     size_t len, float eps)
#   a0=input, a1=output, a2=gamma, a3=beta, a4=len, fa0=eps

    .text
    .global layernorm_f32
    .type   layernorm_f32, @function

layernorm_f32:
    beqz    a4, .Ldone

    addi    sp, sp, -64
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    sd      s3, 24(sp)
    sd      s4, 32(sp)
    fsd     fs0, 40(sp)
    fsd     fs1, 48(sp)
    fsd     fs2, 56(sp)

    mv      s0, a0                  # input
    mv      s1, a1                  # output
    mv      s2, a2                  # gamma
    mv      s3, a3                  # beta
    mv      s4, a4                  # len
    fmv.s   fs1, fa0               # eps

    # ===== Pass 1: mean (pointer increment) =====
    fcvt.s.w ft0, zero              # sum = 0
    mv      t3, s0                  # input ptr
    li      t1, 0
.Lmean_loop:
    bge     t1, s4, .Lmean_done
    flw     ft1, 0(t3)
    fadd.s  ft0, ft0, ft1
    addi    t3, t3, 4
    addi    t1, t1, 1
    j       .Lmean_loop
.Lmean_done:
    fcvt.s.wu ft1, s4               # len as float
    fdiv.s  fs0, ft0, ft1           # fs0 = mean

    # ===== Pass 2: variance (pointer increment) =====
    fcvt.s.w ft0, zero              # var_sum = 0
    mv      t3, s0                  # input ptr
    li      t1, 0
.Lvar_loop:
    bge     t1, s4, .Lvar_done
    flw     ft1, 0(t3)
    fsub.s  ft1, ft1, fs0           # x - mean
    fmul.s  ft1, ft1, ft1           # (x-mean)²
    fadd.s  ft0, ft0, ft1
    addi    t3, t3, 4
    addi    t1, t1, 1
    j       .Lvar_loop
.Lvar_done:
    fcvt.s.wu ft1, s4
    fdiv.s  ft0, ft0, ft1           # var

    # Save mean before overwriting fs0
    fmv.s   fs2, fs0               # fs2 = mean (preserved)

    # inv_std = 1 / sqrt(var + eps)
    fadd.s  ft0, ft0, fs1           # var + eps
    fsqrt.s ft0, ft0
    la      t0, .Lone
    flw     ft1, 0(t0)
    fdiv.s  fs0, ft1, ft0           # fs0 = inv_std

    # ===== Pass 3: Normalize, scale, shift (pointer increment) =====
    mv      t3, s0                  # input ptr
    mv      t4, s1                  # output ptr
    mv      t5, s2                  # gamma ptr
    mv      t6, s3                  # beta ptr
    li      t1, 0
.Lnorm_loop:
    bge     t1, s4, .Lnorm_done
    flw     ft1, 0(t3)             # input[i]
    fsub.s  ft1, ft1, fs2          # x - mean (fs2 has preserved mean)
    fmul.s  ft1, ft1, fs0          # * inv_std
    flw     ft2, 0(t5)             # gamma[i]
    fmul.s  ft1, ft1, ft2
    flw     ft2, 0(t6)             # beta[i]
    fadd.s  ft1, ft1, ft2
    fsw     ft1, 0(t4)             # output[i]
    addi    t3, t3, 4
    addi    t4, t4, 4
    addi    t5, t5, 4
    addi    t6, t6, 4
    addi    t1, t1, 1
    j       .Lnorm_loop

.Lnorm_done:
    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    ld      s3, 24(sp)
    ld      s4, 32(sp)
    fld     fs0, 40(sp)
    fld     fs1, 48(sp)
    fld     fs2, 56(sp)
    addi    sp, sp, 64
.Ldone:
    ret
    .size   layernorm_f32, . - layernorm_f32

    .section .rodata
    .align 4
.Lone:
    .float 1.0
