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

#endif
