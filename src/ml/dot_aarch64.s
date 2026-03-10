// NEON dot product — AArch64 (GAS, AAPCS64)
// int32_t dot_i8(const int8_t *a, const uint8_t *b, size_t len)
//   x0 = a (signed int8)
//   x1 = b (unsigned uint8)
//   x2 = len
//   returns sum of a[i]*b[i] in w0
//
// Uses smull/smull2 to multiply int8 pairs into int16, then accumulates
// into int32 via saddlp. Processes 16 bytes per iteration.
// For uint8 values > 127, we widen both operands to int16 first to
// preserve unsigned interpretation of b.

    .text
    .global dot_i8
    .type   dot_i8, %function

dot_i8:
    movi        v4.4s, #0              // zero accumulator (4 × int32)

    cmp         x2, #16
    b.lo        .Ltail_setup

.Lloop16:
    ld1         {v0.16b}, [x0], #16    // load 16 signed bytes from a
    ld1         {v1.16b}, [x1], #16    // load 16 unsigned bytes from b

    // Widen a (signed) to int16
    sxtl        v2.8h, v0.8b           // sign-extend low 8 bytes of a → int16
    sxtl2       v3.8h, v0.16b          // sign-extend high 8 bytes of a → int16

    // Widen b (unsigned) to int16
    uxtl        v5.8h, v1.8b           // zero-extend low 8 bytes of b → int16
    uxtl2       v6.8h, v1.16b          // zero-extend high 8 bytes of b → int16

    // Multiply int16 × int16 → int32 and accumulate
    smlal       v4.4s, v2.4h, v5.4h    // low 4 products of low halves
    smlal2      v4.4s, v2.8h, v5.8h    // high 4 products of low halves

    smlal       v4.4s, v3.4h, v6.4h    // low 4 products of high halves
    smlal2      v4.4s, v3.8h, v6.8h    // high 4 products of high halves

    sub         x2, x2, #16
    cmp         x2, #16
    b.hs        .Lloop16

.Ltail_setup:
    // Horizontal sum of v4.4s → w9 (manual, wider compatibility)
    addp        v4.4s, v4.4s, v4.4s    // pairwise add: [a+b, c+d, a+b, c+d]
    addp        v4.4s, v4.4s, v4.4s    // pairwise add: [sum, sum, sum, sum]
    mov         w9, v4.s[0]            // extract to scratch register

    // Scalar cleanup for remaining elements (x2 < 16)
    cbz         x2, .Ldone

.Lscalar:
    ldrsb       w3, [x0], #1           // load signed byte from a
    ldrb        w4, [x1], #1           // load unsigned byte from b
    mul         w3, w3, w4             // signed × unsigned (in 32-bit)
    add         w9, w9, w3             // accumulate (w9, not w0!)
    subs        x2, x2, #1
    b.ne        .Lscalar

.Ldone:
    mov         w0, w9                 // return value in w0
    ret

    .size   dot_i8, . - dot_i8
