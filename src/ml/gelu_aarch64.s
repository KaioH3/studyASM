// GELU activation (NEON) — AArch64 (GAS, AAPCS64)
// void gelu_f32(float *data, size_t len)
//   x0 = data (float32, in-place)
//   x1 = len
//
// gelu(x) = x * sigmoid(COEFF * (x + 0.044715 * x³))
// where COEFF = 2*sqrt(2/pi) ≈ 1.5957691216
// Used in GPT, BERT, ViT, and most transformers.

    .text
    .global gelu_f32
    .type   gelu_f32, %function

gelu_f32:
    adr     x9, .Lconsts
    ld1r    {v16.4s}, [x9], #4      // log2(e)
    ld1r    {v17.4s}, [x9], #4      // ln(2)
    ld1r    {v18.4s}, [x9], #4      // c5
    ld1r    {v19.4s}, [x9], #4      // c4
    ld1r    {v20.4s}, [x9], #4      // c3
    ld1r    {v21.4s}, [x9], #4      // c2
    ld1r    {v22.4s}, [x9], #4      // one
    ld1r    {v23.4s}, [x9], #4      // clamp_hi
    ld1r    {v24.4s}, [x9], #4      // clamp_lo
    ld1r    {v26.4s}, [x9], #4      // gelu_coeff
    ld1r    {v27.4s}, [x9]          // gelu_cubic
    movi    v25.4s, #127

    cmp     x1, #4
    b.lo    .Ltail

.Lloop4:
    ld1     {v6.4s}, [x0]           // save original x

    // arg = COEFF * (x + 0.044715 * x³)
    fmul    v0.4s, v6.4s, v6.4s     // x²
    fmul    v0.4s, v0.4s, v6.4s     // x³
    fmul    v0.4s, v0.4s, v27.4s    // 0.044715*x³
    fadd    v0.4s, v0.4s, v6.4s     // x + 0.044715*x³
    fmul    v0.4s, v0.4s, v26.4s    // arg

    // sigmoid(-arg)
    fneg    v0.4s, v0.4s            // z = -arg
    fmax    v0.4s, v0.4s, v24.4s
    fmin    v0.4s, v0.4s, v23.4s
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
    fmul    v3.4s, v3.4s, v4.4s     // exp(-arg)

    // gelu = x / (1 + exp(-arg)) — frecpe + 2x NR
    fadd    v3.4s, v3.4s, v22.4s          // denom
    frecpe  v5.4s, v3.4s
    frecps  v7.4s, v3.4s, v5.4s
    fmul    v5.4s, v5.4s, v7.4s           // iter 1
    frecps  v7.4s, v3.4s, v5.4s
    fmul    v5.4s, v5.4s, v7.4s           // iter 2
    fmul    v3.4s, v6.4s, v5.4s           // x * 1/denom

    st1     {v3.4s}, [x0], #16
    subs    x1, x1, #4
    cmp     x1, #4
    b.hs    .Lloop4

.Ltail:
    cbz     x1, .Ldone

.Lscalar:
    // Reuse NEON constant registers (s16-s24, s26=coeff, s27=cubic)
    ldr     s6, [x0]
    // arg = COEFF * (x + 0.044715*x³)
    fmul    s0, s6, s6              // x²
    fmul    s0, s0, s6              // x³
    fmul    s0, s0, s27             // 0.044715*x³
    fadd    s0, s0, s6              // x + 0.044715*x³
    fmul    s0, s0, s26             // arg
    fneg    s0, s0
    fmax    s0, s0, s24             // clamp_lo
    fmin    s0, s0, s23             // clamp_hi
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
    fadd    s3, s3, s22             // 1 + exp(-arg)
    // reciprocal + 2x NR
    frecpe  s5, s3
    frecps  s7, s3, s5
    fmul    s5, s5, s7
    frecps  s7, s3, s5
    fmul    s5, s5, s7
    fmul    s3, s6, s5              // x * 1/denom
    str     s3, [x0], #4
    subs    x1, x1, #1
    b.ne    .Lscalar

.Ldone:
    ret
    .size   gelu_f32, . - gelu_f32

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
    .float 88.0
    .float -88.0
    .float 1.5957691216
    .float 0.044715
// Scalar path reuses v16-v27, no duplicate data needed
