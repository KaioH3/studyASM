# INT8 Matrix multiply (scalar) — RISC-V 64 (GAS)
# void gemm_i8(const int8_t *A, const uint8_t *B, int32_t *C,
#              size_t M, size_t N, size_t K)
#   a0 = A [M×K, row-major, signed]
#   a1 = B [K×N, row-major, unsigned]
#   a2 = C [M×N, row-major, int32]
#   a3 = M
#   a4 = N
#   a5 = K
#
# C[i][j] = sum_k A[i][k] * B[k][j]

    .text
    .global gemm_i8
    .type   gemm_i8, @function

gemm_i8:
    # Save callee-saved registers
    addi    sp, sp, -64
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    sd      s3, 24(sp)
    sd      s4, 32(sp)
    sd      s5, 40(sp)
    sd      s6, 48(sp)
    sd      s7, 56(sp)

    mv      s0, a0              # A
    mv      s1, a1              # B
    mv      s2, a2              # C
    mv      s3, a3              # M
    mv      s4, a4              # N
    mv      s5, a5              # K

    li      s6, 0               # i = 0

.Lloop_i:
    bge     s6, s3, .Ldone

    li      s7, 0               # j = 0

.Lloop_j:
    bge     s7, s4, .Lnext_i

    # Compute C[i][j] (pointer increment for B)
    li      t0, 0               # accumulator
    li      t1, 0               # k = 0

    # A_row = A + i*K
    mul     t2, s6, s5
    add     t2, s0, t2          # &A[i*K]

    # B_col_ptr = B + j (starting B pointer for column j)
    add     t5, s1, s7          # &B[0*N + j]

.Lloop_k:
    bge     t1, s5, .Lstore

    # a_val = A[i*K + k] (signed)
    add     t3, t2, t1
    lb      t4, 0(t3)

    # b_val = B[k*N + j] (unsigned) — via pointer
    lbu     t6, 0(t5)

    # accumulate
    mul     t3, t4, t6
    add     t0, t0, t3

    add     t5, t5, s4          # B_ptr += N (next row of B)
    addi    t1, t1, 1
    j       .Lloop_k

.Lstore:
    # C[i*N + j] = accumulator
    mul     t3, s6, s4
    add     t3, t3, s7
    slli    t3, t3, 2           # *4 for int32
    add     t3, s2, t3
    sw      t0, 0(t3)

    addi    s7, s7, 1
    j       .Lloop_j

.Lnext_i:
    addi    s6, s6, 1
    j       .Lloop_i

.Ldone:
    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    ld      s3, 24(sp)
    ld      s4, 32(sp)
    ld      s5, 40(sp)
    ld      s6, 48(sp)
    ld      s7, 56(sp)
    addi    sp, sp, 64
    ret

    .size   gemm_i8, . - gemm_i8
