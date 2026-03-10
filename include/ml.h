#ifndef ML_H
#define ML_H

#include <stdint.h>
#include <stddef.h>

/* ===== INT8 Primitives ===== */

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

/* ===== Float32 Activations (Transformer ops) ===== */

/* Sigmoid: data[i] = 1/(1+exp(-data[i])), float32 in-place.
   Uses degree-5 polynomial exp approximation (~2e-7 relative error). */
void sigmoid_f32(float *data, size_t len);

/* SiLU/Swish: data[i] = data[i] * sigmoid(data[i]), float32 in-place.
   Used in LLaMA, Mistral, and modern LLMs. */
void silu_f32(float *data, size_t len);

/* GELU (tanh approx): gelu(x) = x*sigmoid(1.5958*(x+0.044715*x³)).
   Used in GPT, BERT, ViT. Float32 in-place. */
void gelu_f32(float *data, size_t len);

/* Softmax: output[i] = exp(input[i]-max) / sum(exp(input[j]-max)).
   Numerically stable 3-pass (max, exp+sum, normalize). */
void softmax_f32(const float *input, float *output, size_t len);

/* LayerNorm: output[i] = gamma[i]*(input[i]-mean)/sqrt(var+eps) + beta[i].
   3-pass (mean, variance, normalize+affine). */
void layernorm_f32(const float *input, float *output,
                    const float *gamma, const float *beta,
                    size_t len, float eps);

#endif
