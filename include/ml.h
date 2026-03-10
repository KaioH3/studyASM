#ifndef ML_H
#define ML_H

#include <stdint.h>
#include <stddef.h>

/* Dot product of int8 × uint8 vectors, returns int32 accumulator */
int32_t dot_i8(const int8_t *a, const uint8_t *b, size_t len);

/* Matrix multiply: C[M×N] = A[M×K] × B[K×N], all INT8, result INT32 */
void gemm_i8(const int8_t *A, const uint8_t *B, int32_t *C,
             size_t M, size_t N, size_t K);

/* ReLU activation in-place: max(0, x) for each signed byte */
void relu_i8(int8_t *data, size_t len);

/* SIMD-optimized GEMM: same semantics as gemm_i8, vectorized along N.
   AVX2 on x86_64 (8 columns/iter), NEON on AArch64 (4 columns/iter).
   Not available on RISC-V (no vector extension in base config). */
#if defined(__x86_64__) || defined(_M_X64) || defined(__aarch64__)
void gemm_i8_simd(const int8_t *A, const uint8_t *B, int32_t *C,
                   size_t M, size_t N, size_t K);
#endif

#endif
