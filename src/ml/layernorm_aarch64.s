// LayerNorm (NEON) — AArch64 (GAS, AAPCS64)
// void layernorm_f32(const float *input, float *output,
//                     const float *gamma, const float *beta,
//                     size_t len, float eps)
//   x0=input, x1=output, x2=gamma, x3=beta, x4=len, s0=eps

    .text
    .global layernorm_f32
    .type   layernorm_f32, %function

layernorm_f32:
    stp     x19, x20, [sp, #-48]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]

    mov     x19, x0                 // input
    mov     x20, x1                 // output
    mov     x21, x2                 // gamma
    mov     x22, x3                 // beta
    mov     x23, x4                 // len
    fmov    s16, s0                 // eps

    // ===== Pass 1: mean = sum / len =====
    movi    v0.4s, #0
    mov     x5, x23
    mov     x6, x19

.Lmean4:
    cmp     x5, #4
    b.lo    .Lmean_hsum
    ld1     {v1.4s}, [x6], #16
    fadd    v0.4s, v0.4s, v1.4s
    sub     x5, x5, #4
    b       .Lmean4

.Lmean_hsum:
    faddp   v0.4s, v0.4s, v0.4s
    faddp   v0.4s, v0.4s, v0.4s
    cbz     x5, .Lmean_done
.Lmean_scalar:
    ldr     s1, [x6], #4
    fadd    s0, s0, s1
    subs    x5, x5, #1
    b.ne    .Lmean_scalar
.Lmean_done:
    // mean = sum / len
    ucvtf   s1, x23
    fdiv    s0, s0, s1
    dup     v28.4s, v0.s[0]         // broadcast mean

    // ===== Pass 2: var = sum((x-mean)²) / len =====
    movi    v0.4s, #0
    mov     x5, x23
    mov     x6, x19

.Lvar4:
    cmp     x5, #4
    b.lo    .Lvar_hsum
    ld1     {v1.4s}, [x6], #16
    fsub    v1.4s, v1.4s, v28.4s
    fmul    v1.4s, v1.4s, v1.4s
    fadd    v0.4s, v0.4s, v1.4s
    sub     x5, x5, #4
    b       .Lvar4

.Lvar_hsum:
    faddp   v0.4s, v0.4s, v0.4s
    faddp   v0.4s, v0.4s, v0.4s
    cbz     x5, .Lvar_done
.Lvar_scalar:
    ldr     s1, [x6], #4
    fsub    s1, s1, s28
    fmul    s1, s1, s1
    fadd    s0, s0, s1
    subs    x5, x5, #1
    b.ne    .Lvar_scalar
.Lvar_done:
    ucvtf   s1, x23
    fdiv    s0, s0, s1              // var

    // inv_std = 1 / sqrt(var + eps) — frsqrte + 2x NR
    fadd    s0, s0, s16               // x = var + eps
    frsqrte s1, s0                    // ~8-bit 1/sqrt(x)
    fmul    s2, s1, s1                // e²
    frsqrts s2, s0, s2                // (3 - x*e²)/2
    fmul    s1, s1, s2                // iter 1 (~16-bit)
    fmul    s2, s1, s1                // e²
    frsqrts s2, s0, s2
    fmul    s0, s1, s2                // iter 2 (~23-bit rsqrt)
    dup     v29.4s, v0.s[0]         // broadcast inv_std

    // ===== Pass 3: Normalize, scale, shift =====
    mov     x5, x23
    mov     x6, x19
    mov     x7, x20
    mov     x8, x21
    mov     x9, x22

.Lnorm4:
    cmp     x5, #4
    b.lo    .Lnorm_scalar_start
    ld1     {v0.4s}, [x6], #16     // input
    fsub    v0.4s, v0.4s, v28.4s    // x - mean
    fmul    v0.4s, v0.4s, v29.4s    // * inv_std
    ld1     {v1.4s}, [x8], #16     // gamma
    fmul    v0.4s, v0.4s, v1.4s
    ld1     {v2.4s}, [x9], #16     // beta
    fadd    v0.4s, v0.4s, v2.4s
    st1     {v0.4s}, [x7], #16
    sub     x5, x5, #4
    b       .Lnorm4

.Lnorm_scalar_start:
    cbz     x5, .Ldone
.Lnorm_scalar:
    ldr     s0, [x6], #4
    fsub    s0, s0, s28
    fmul    s0, s0, s29
    ldr     s1, [x8], #4
    fmul    s0, s0, s1
    ldr     s2, [x9], #4
    fadd    s0, s0, s2
    str     s0, [x7], #4
    subs    x5, x5, #1
    b.ne    .Lnorm_scalar

.Ldone:
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #48
    ret

    .size   layernorm_f32, . - layernorm_f32
