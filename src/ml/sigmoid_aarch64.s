// Sigmoid activation (NEON) — AArch64 (GAS, AAPCS64)
// void sigmoid_f32(float *data, size_t len)
//   x0 = data (float32, in-place)
//   x1 = len
//
// Computes: data[i] = 1 / (1 + exp(-data[i]))
//
// Polynomial exp approximation (degree 5, Horner):
//   exp(x) = 2^n * P(r)
//   n = round(x * log2(e)),  r = x - n * ln(2)
//   P(r) = 1 + r*(1 + r*(1/2 + r*(1/6 + r*(1/24 + r/120))))
//
// Processes 4 float32 per NEON iteration.

    .text
    .global sigmoid_f32
    .type   sigmoid_f32, %function

sigmoid_f32:
    // Preload constants into NEON registers
    adr     x9, .Lconsts
    ld1r    {v16.4s}, [x9], #4      // log2(e)
    ld1r    {v17.4s}, [x9], #4      // ln(2)
    ld1r    {v18.4s}, [x9], #4      // c5 = 1/120
    ld1r    {v19.4s}, [x9], #4      // c4 = 1/24
    ld1r    {v20.4s}, [x9], #4      // c3 = 1/6
    ld1r    {v21.4s}, [x9], #4      // c2 = 1/2
    ld1r    {v22.4s}, [x9], #4      // one = 1.0
    ld1r    {v23.4s}, [x9], #4      // clamp_hi = 88.0
    ld1r    {v24.4s}, [x9]          // clamp_lo = -88.0
    movi    v25.4s, #127            // exponent bias (int32)

    cmp     x1, #4
    b.lo    .Ltail

.Lloop4:
    ld1     {v0.4s}, [x0]           // load 4 floats (x)

    // z = -x
    fneg    v0.4s, v0.4s

    // Clamp z to [-88, 88]
    fmax    v0.4s, v0.4s, v24.4s
    fmin    v0.4s, v0.4s, v23.4s

    // n = round(z * log2(e))
    fmul    v1.4s, v0.4s, v16.4s
    frintn  v1.4s, v1.4s

    // r = z - n * ln(2)
    fmul    v2.4s, v1.4s, v17.4s
    fsub    v0.4s, v0.4s, v2.4s

    // Horner polynomial for exp(r)
    fmul    v3.4s, v18.4s, v0.4s    // c5 * r
    fadd    v3.4s, v3.4s, v19.4s    // + c4
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v20.4s    // + c3
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v21.4s    // + c2
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v22.4s    // + 1
    fmul    v3.4s, v3.4s, v0.4s
    fadd    v3.4s, v3.4s, v22.4s    // exp(r)

    // 2^n via exponent field: float(2^n) = (n+127) << 23
    fcvtns  v4.4s, v1.4s            // float n → int32
    add     v4.4s, v4.4s, v25.4s    // n + 127
    shl     v4.4s, v4.4s, #23       // shift to exponent field

    // exp(z) = exp(r) * 2^n  (v4 bits reinterpreted as float)
    fmul    v3.4s, v3.4s, v4.4s

    // sigmoid = 1 / (1 + exp(z))
    fadd    v3.4s, v3.4s, v22.4s
    fdiv    v3.4s, v22.4s, v3.4s

    st1     {v3.4s}, [x0], #16
    subs    x1, x1, #4
    cmp     x1, #4
    b.hs    .Lloop4

.Ltail:
    cbz     x1, .Ldone

.Lscalar:
    ldr     s0, [x0]
    fneg    s0, s0
    adr     x9, .Lclamp_hi
    ldr     s7, [x9]
    adr     x9, .Lclamp_lo
    ldr     s6, [x9]
    fmax    s0, s0, s6
    fmin    s0, s0, s7
    adr     x9, .Llog2e
    ldr     s7, [x9]
    fmul    s1, s0, s7
    frintn  s1, s1
    adr     x9, .Lln2
    ldr     s7, [x9]
    fmul    s2, s1, s7
    fsub    s0, s0, s2
    adr     x9, .Lscalar_consts
    ldr     s3, [x9]                // c5
    fmul    s3, s3, s0
    ldr     s7, [x9, #4]            // c4
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    ldr     s7, [x9, #8]            // c3
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    ldr     s7, [x9, #12]           // c2
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    adr     x9, .Lone
    ldr     s7, [x9]
    fadd    s3, s3, s7
    fmul    s3, s3, s0
    fadd    s3, s3, s7              // exp(r)
    fcvtns  w9, s1
    add     w9, w9, #127
    lsl     w9, w9, #23
    fmov    s4, w9
    fmul    s3, s3, s4
    fadd    s3, s3, s7
    fdiv    s3, s7, s3
    str     s3, [x0], #4
    subs    x1, x1, #1
    b.ne    .Lscalar

.Ldone:
    ret
    .size   sigmoid_f32, . - sigmoid_f32

    .section .rodata
    .align 4
.Lconsts:
    .float 1.44269504089           // log2(e)
    .float 0.693147180559945       // ln(2)
    .float 0.00833333333333        // c5 = 1/120
    .float 0.04166666666667        // c4 = 1/24
    .float 0.16666666666667        // c3 = 1/6
    .float 0.5                     // c2 = 1/2
    .float 1.0                     // one
    .float 88.0                    // clamp_hi
    .float -88.0                   // clamp_lo

// Aliases for scalar path
.Llog2e:
    .float 1.44269504089
.Lln2:
    .float 0.693147180559945
.Lscalar_consts:
    .float 0.00833333333333        // c5
    .float 0.04166666666667        // c4
    .float 0.16666666666667        // c3
    .float 0.5                     // c2
.Lone:
    .float 1.0
.Lclamp_hi:
    .float 88.0
.Lclamp_lo:
    .float -88.0
