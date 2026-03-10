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

    // gelu = x / (1 + exp(-arg))
    fadd    v3.4s, v3.4s, v22.4s
    fdiv    v3.4s, v6.4s, v3.4s

    st1     {v3.4s}, [x0], #16
    subs    x1, x1, #4
    cmp     x1, #4
    b.hs    .Lloop4

.Ltail:
    cbz     x1, .Ldone

.Lscalar:
    ldr     s6, [x0]
    // arg = COEFF * (x + 0.044715*x³)
    fmul    s0, s6, s6
    fmul    s0, s0, s6
    adr     x9, .Lgelu_cubic
    ldr     s7, [x9]
    fmul    s0, s0, s7
    fadd    s0, s0, s6
    adr     x9, .Lgelu_coeff
    ldr     s7, [x9]
    fmul    s0, s0, s7
    fneg    s0, s0
    adr     x9, .Lclamp_lo
    ldr     s7, [x9]
    fmax    s0, s0, s7
    adr     x9, .Lclamp_hi
    ldr     s7, [x9]
    fmin    s0, s0, s7
    adr     x9, .Llog2e
    ldr     s7, [x9]
    fmul    s1, s0, s7
    frintn  s1, s1
    adr     x9, .Lln2
    ldr     s7, [x9]
    fmul    s2, s1, s7
    fsub    s0, s0, s2
    adr     x9, .Lsc
    ldr     s3, [x9]
    fmul    s3, s3, s0
    ldr     s7, [x9, #4]
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    ldr     s7, [x9, #8]
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    ldr     s7, [x9, #12]
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    adr     x9, .Lone
    ldr     s7, [x9]
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    fadd    s3, s3, s7
    fcvtns  w9, s1
    add     w9, w9, #127
    lsl     w9, w9, #23
    fmov    s4, w9
    fmul    s3, s3, s4
    fadd    s3, s3, s7
    fdiv    s3, s6, s3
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
.Llog2e:
    .float 1.44269504089
.Lln2:
    .float 0.693147180559945
.Lsc:
    .float 0.00833333333333
    .float 0.04166666666667
    .float 0.16666666666667
    .float 0.5
.Lone:
    .float 1.0
.Lclamp_hi:
    .float 88.0
.Lclamp_lo:
    .float -88.0
.Lgelu_coeff:
    .float 1.5957691216
.Lgelu_cubic:
    .float 0.044715
