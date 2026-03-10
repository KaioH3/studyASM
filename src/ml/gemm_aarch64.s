// INT8 Matrix multiply (scalar) — AArch64 (GAS, AAPCS64)
// void gemm_i8(const int8_t *A, const uint8_t *B, int32_t *C,
//              size_t M, size_t N, size_t K)
//   x0 = A [M×K, row-major, signed]
//   x1 = B [K×N, row-major, unsigned]
//   x2 = C [M×N, row-major, int32]
//   x3 = M
//   x4 = N
//   x5 = K
//
// C[i][j] = sum_k A[i][k] * B[k][j]

    .text
    .global gemm_i8
    .type   gemm_i8, %function

gemm_i8:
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

    mov     x26, #0             // j = 0

.Lloop_j:
    cmp     x26, x23
    b.hs    .Lnext_i

    // Compute C[i][j]
    mov     w9, #0              // accumulator = 0
    mov     x10, #0             // k = 0

    // A_row = A + i*K
    mul     x11, x25, x24
    add     x11, x19, x11      // &A[i*K]

.Lloop_k:
    cmp     x10, x24
    b.hs    .Lstore

    // a_val = A[i*K + k] (signed)
    ldrsb   w12, [x11, x10]

    // b_val = B[k*N + j] (unsigned)
    mul     x13, x10, x23
    add     x13, x13, x26
    ldrb    w14, [x20, x13]

    // accumulate
    mul     w15, w12, w14
    add     w9, w9, w15

    add     x10, x10, #1
    b       .Lloop_k

.Lstore:
    // C[i*N + j] = accumulator
    mul     x13, x25, x23
    add     x13, x13, x26
    str     w9, [x21, x13, lsl #2]

    add     x26, x26, #1
    b       .Lloop_j

.Lnext_i:
    add     x25, x25, #1
    b       .Lloop_i

.Ldone:
    ldp     x25, x26, [sp, #48]
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #64
    ret

    .size   gemm_i8, . - gemm_i8
