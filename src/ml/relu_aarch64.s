// ReLU activation (NEON) — AArch64 (GAS, AAPCS64)
// void relu_i8(int8_t *data, size_t len)
//   x0 = data (signed int8, in-place)
//   x1 = len
//
// max(0, x) for each signed byte using NEON smax with zero vector.
// Processes 16 bytes per iteration.

    .text
    .global relu_i8
    .type   relu_i8, %function

relu_i8:
    movi        v0.16b, #0             // zero vector

    cmp         x1, #16
    b.lo        .Ltail

.Lloop16:
    ld1         {v1.16b}, [x0]         // load 16 signed bytes
    smax        v1.16b, v1.16b, v0.16b // max(x, 0) per byte
    st1         {v1.16b}, [x0], #16    // store and advance
    sub         x1, x1, #16
    cmp         x1, #16
    b.hs        .Lloop16

.Ltail:
    cbz         x1, .Ldone

.Lscalar:
    ldrsb       w2, [x0]              // load signed byte
    cmp         w2, #0
    csel        w2, wzr, w2, lt       // if negative, use 0
    strb        w2, [x0], #1
    subs        x1, x1, #1
    b.ne        .Lscalar

.Ldone:
    ret

    .size   relu_i8, . - relu_i8
