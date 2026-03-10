// NEON GEMM INT8 — AArch64 (GAS, AAPCS64)
// void gemm_i8_simd(const int8_t *A, const uint8_t *B, int32_t *C,
//                    size_t M, size_t N, size_t K)
//   x0 = A [M×K, row-major, signed]
//   x1 = B [K×N, row-major, unsigned]
//   x2 = C [M×N, row-major, int32]
//   x3 = M
//   x4 = N
//   x5 = K
//
// Vectorizes along the N dimension: processes 4 output columns per iteration.
// For each element C[i][j..j+3], broadcasts A[i][k] to 4 int32 lanes and
// multiplies by B[k][j..j+3] (zero-extended from uint8 to int32).
//
// Key instructions:
//   dup   v.4s  — replicate A[i][k] across 4 lanes
//   uxtl         — zero-extend uint8 → uint16 → uint32
//   mla   v.4s  — 4 × int32 multiply-accumulate
//
// Speedup: ~4x over scalar (4 outputs per k iteration vs 1)

    .text
    .global gemm_i8_simd
    .type   gemm_i8_simd, %function

gemm_i8_simd:
    stp     x19, x20, [sp, #-64]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]
    stp     x25, x26, [sp, #48]

    mov     x19, x0             // A
    mov     x20, x1             // B
    mov     x21, x2             // C
    mov     x22, x3             // M
    mov     x23, x4             // N
    mov     x24, x5             // K

    mov     x25, #0             // i = 0

.Lloop_i:
    cmp     x25, x22
    b.hs    .Ldone

    // a_row = A + i*K
    mul     x9, x25, x24
    add     x9, x19, x9        // x9 = &A[i*K]

    // c_row = C + i*N*4
    mul     x10, x25, x23
    add     x10, x21, x10, lsl #2  // x10 = &C[i*N] (int32 stride)

    mov     x26, #0             // j = 0

.Lloop_j4:
    // Need at least 4 columns remaining
    add     x11, x26, #4
    cmp     x11, x23
    b.hi    .Ltail_j

    // acc = zero
    movi    v0.4s, #0

    // b_col = B + j (start at row 0, column j)
    add     x11, x20, x26      // x11 walks down column j of B
    mov     x12, #0             // k = 0

.Lloop_k:
    cmp     x12, x24
    b.hs    .Lstore4

    // Broadcast A[i*K + k] (signed byte → int32) to 4 lanes
    ldrsb   w13, [x9, x12]
    dup     v1.4s, w13

    // Load B[k*N + j .. j+3]: 4 unsigned bytes → 4 int32
    ldr     s2, [x11]           // load 4 bytes, zeroes upper bits
    uxtl    v2.8h, v2.8b       // zero-extend 8 bytes → 8 halfwords
    uxtl    v2.4s, v2.4h       // zero-extend 4 halfwords → 4 words

    // Multiply-accumulate
    mla     v0.4s, v1.4s, v2.4s

    add     x11, x11, x23      // b_col += N (advance to next row of B)
    add     x12, x12, #1
    b       .Lloop_k

.Lstore4:
    // Store 4 int32 results to C[i*N + j .. j+3]
    add     x13, x10, x26, lsl #2
    st1     {v0.4s}, [x13]

    add     x26, x26, #4
    b       .Lloop_j4

.Ltail_j:
    // Scalar cleanup for remaining columns (fewer than 4)
    cmp     x26, x23
    b.hs    .Lnext_i

    mov     w14, #0             // accumulator = 0
    add     x11, x20, x26      // b_col = B + j
    mov     x12, #0             // k = 0

.Lscalar_k:
    cmp     x12, x24
    b.hs    .Lscalar_store

    ldrsb   w13, [x9, x12]     // A[i*K + k] (signed)
    ldrb    w15, [x11]          // B[k*N + j] (unsigned)
    mul     w16, w13, w15
    add     w14, w14, w16

    add     x11, x11, x23      // b_col += N
    add     x12, x12, #1
    b       .Lscalar_k

.Lscalar_store:
    add     x13, x10, x26, lsl #2
    str     w14, [x13]
    add     x26, x26, #1
    b       .Ltail_j

.Lnext_i:
    add     x25, x25, #1
    b       .Lloop_i

.Ldone:
    ldp     x25, x26, [sp, #48]
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #64
    ret

    .size   gemm_i8_simd, . - gemm_i8_simd
