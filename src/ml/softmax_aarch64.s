// Softmax (NEON) — AArch64 (GAS, AAPCS64)
// void softmax_f32(const float *input, float *output, size_t len)
//   x0 = input, x1 = output, x2 = len
//
// Numerically stable 3-pass softmax:
//   Pass 1: max = max(input)
//   Pass 2: output[i] = exp(input[i] - max), sum += output[i]
//   Pass 3: output[i] /= sum

    .text
    .global softmax_f32
    .type   softmax_f32, %function

softmax_f32:
    stp     x19, x20, [sp, #-32]!
    stp     x21, x22, [sp, #16]

    mov     x19, x0                 // input
    mov     x20, x1                 // output
    mov     x21, x2                 // len

    // Load exp constants
    adr     x9, .Lconsts
    ld1r    {v16.4s}, [x9], #4      // log2(e)
    ld1r    {v17.4s}, [x9], #4      // ln(2)
    ld1r    {v18.4s}, [x9], #4      // c5
    ld1r    {v19.4s}, [x9], #4      // c4
    ld1r    {v20.4s}, [x9], #4      // c3
    ld1r    {v21.4s}, [x9], #4      // c2
    ld1r    {v22.4s}, [x9], #4      // one
    ld1r    {v23.4s}, [x9]          // clamp_lo (-88)
    movi    v25.4s, #127

    // ===== Pass 1: Find max =====
    adr     x9, .Lneginf
    ld1r    {v0.4s}, [x9]           // max = -inf
    mov     x3, x21
    mov     x4, x19

.Lmax4:
    cmp     x3, #4
    b.lo    .Lmax_hsum
    ld1     {v1.4s}, [x4], #16
    fmax    v0.4s, v0.4s, v1.4s
    sub     x3, x3, #4
    b       .Lmax4

.Lmax_hsum:
    // Horizontal max
    fmaxp   v0.4s, v0.4s, v0.4s
    fmaxp   v0.4s, v0.4s, v0.4s    // max in v0.s[0]
    cbz     x3, .Lmax_done
.Lmax_scalar:
    ldr     s1, [x4], #4
    fmax    s0, s0, s1
    subs    x3, x3, #1
    b.ne    .Lmax_scalar
.Lmax_done:
    dup     v28.4s, v0.s[0]         // broadcast max

    // ===== Pass 2: exp(x-max) and sum =====
    movi    v29.4s, #0              // sum = 0
    mov     x3, x21
    mov     x4, x19
    mov     x5, x20

.Lexp4:
    cmp     x3, #4
    b.lo    .Lexp_hsum
    ld1     {v0.4s}, [x4], #16
    fsub    v0.4s, v0.4s, v28.4s    // x - max
    fmax    v0.4s, v0.4s, v23.4s    // clamp
    fmul    v1.4s, v0.4s, v16.4s
    frintn  v1.4s, v1.4s
    fmul    v2.4s, v1.4s, v17.4s
    fsub    v0.4s, v0.4s, v2.4s
    fmul    v3.4s, v18.4s, v0.4s
    fadd    v3.4s, v3.4s, v19.4s
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v20.4s
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v21.4s
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v22.4s
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v22.4s
    fcvtns  v4.4s, v1.4s
    add     v4.4s, v4.4s, v25.4s
    shl     v4.4s, v4.4s, #23
    fmul    v3.4s, v3.4s, v4.4s
    st1     {v3.4s}, [x5], #16
    fadd    v29.4s, v29.4s, v3.4s
    sub     x3, x3, #4
    b       .Lexp4

.Lexp_hsum:
    faddp   v29.4s, v29.4s, v29.4s
    faddp   v29.4s, v29.4s, v29.4s  // sum in v29.s[0]
    cbz     x3, .Lexp_done
.Lexp_scalar:
    // Reuse NEON constant registers (s16-s23)
    ldr     s0, [x4], #4
    fsub    s0, s0, s28
    fmax    s0, s0, s23             // clamp_lo
    fmul    s1, s0, s16             // * log2(e)
    frintn  s1, s1
    fmul    s2, s1, s17             // * ln(2)
    fsub    s0, s0, s2
    fmul    s3, s18, s0             // c5 * r
    fadd    s3, s3, s19             // + c4
    fmul    s3, s3, s0
    fadd    s3, s3, s20             // + c3
    fmul    s3, s3, s0
    fadd    s3, s3, s21             // + c2
    fmul    s3, s3, s0
    fadd    s3, s3, s22             // + 1.0
    fmul    s3, s3, s0
    fadd    s3, s3, s22             // exp(r)
    fcvtns  w9, s1
    add     w9, w9, #127
    lsl     w9, w9, #23
    fmov    s4, w9
    fmul    s3, s3, s4
    str     s3, [x5], #4
    fadd    s29, s29, s3
    subs    x3, x3, #1
    b.ne    .Lexp_scalar
.Lexp_done:

    // ===== Pass 3: Normalize — compute 1/sum once, then multiply =====
    // Scalar reciprocal of sum with 2x NR
    frecpe  s30, s29                    // ~8-bit 1/sum
    frecps  s7, s29, s30
    fmul    s30, s30, s7                // iter 1
    frecps  s7, s29, s30
    fmul    s30, s30, s7                // iter 2 (~23-bit)
    dup     v30.4s, v30.s[0]            // broadcast inv_sum
    mov     x3, x21
    mov     x5, x20

.Lnorm4:
    cmp     x3, #4
    b.lo    .Lnorm_scalar_start
    ld1     {v0.4s}, [x5]
    fmul    v0.4s, v0.4s, v30.4s        // multiply by inv_sum
    st1     {v0.4s}, [x5], #16
    sub     x3, x3, #4
    b       .Lnorm4
.Lnorm_scalar_start:
    cbz     x3, .Ldone
.Lnorm_scalar:
    ldr     s0, [x5]
    fmul    s0, s0, s30                 // multiply by inv_sum
    str     s0, [x5], #4
    subs    x3, x3, #1
    b.ne    .Lnorm_scalar

.Ldone:
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #32
    ret
    .size   softmax_f32, . - softmax_f32

    .section .rodata
    .align 4
.Lconsts:
    .float 1.44269504089
    .float 0.693147180559945
    .float 0.00833333333333
    .float 0.04166666666667
    .float 0.16666666666667
    .float 0.5
    .float 1.0
    .float -88.0
.Lneginf:
    .word 0xFF800000
// Scalar path reuses v16-v23, no duplicate data needed
