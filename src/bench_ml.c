#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <stdint.h>
#include <math.h>
#include "ml.h"

#define WARMUP_ITERS   100
#define BENCH_ITERS    1000
#define VEC_SIZE       1024
#define MAT_DIM        64

static volatile int32_t sink32;
static volatile float sinkf;
#define USE_RESULT_32(x) (sink32 = (x))
#define USE_RESULT_F(x)  (sinkf = (x))

static double time_ns(struct timespec *start, struct timespec *end) {
    return (end->tv_sec - start->tv_sec) * 1e9 +
           (end->tv_nsec - start->tv_nsec);
}

typedef struct {
    const char *name;
    double ns_per_iter;
    double ops_per_sec;
} bench_result_t;

static void print_result(bench_result_t *r) {
    printf("  %-20s %10.1f ns/iter  %10.1f Mops/s\n",
           r->name, r->ns_per_iter, r->ops_per_sec);
}

static void print_separator(void) {
    printf("  %-20s %10s           %10s\n",
           "--------------------", "----------", "----------");
}

/* Reference C implementations */
static int32_t dot_i8_c(const int8_t *a, const uint8_t *b, size_t len) {
    int32_t acc = 0;
    for (size_t i = 0; i < len; i++)
        acc += (int32_t)a[i] * (int32_t)b[i];
    return acc;
}

static void gemm_i8_c(const int8_t *A, const uint8_t *B, int32_t *C,
                       size_t M, size_t N, size_t K) {
    for (size_t i = 0; i < M; i++)
        for (size_t j = 0; j < N; j++) {
            int32_t acc = 0;
            for (size_t k = 0; k < K; k++)
                acc += (int32_t)A[i*K + k] * (int32_t)B[k*N + j];
            C[i*N + j] = acc;
        }
}

static void relu_i8_c(int8_t *data, size_t len) {
    for (size_t i = 0; i < len; i++)
        if (data[i] < 0) data[i] = 0;
}

static void sigmoid_f32_c(float *data, size_t len) {
    for (size_t i = 0; i < len; i++)
        data[i] = 1.0f / (1.0f + expf(-data[i]));
}

static void silu_f32_c(float *data, size_t len) {
    for (size_t i = 0; i < len; i++) {
        float s = 1.0f / (1.0f + expf(-data[i]));
        data[i] = data[i] * s;
    }
}

static void gelu_f32_c(float *data, size_t len) {
    for (size_t i = 0; i < len; i++) {
        float x = data[i];
        float t = x + 0.044715f * x * x * x;
        float a = 1.5957691216f * t;
        data[i] = x / (1.0f + expf(-a));
    }
}

static void softmax_f32_c(const float *in, float *out, size_t len) {
    float mx = in[0];
    for (size_t i = 1; i < len; i++) if (in[i] > mx) mx = in[i];
    float sum = 0;
    for (size_t i = 0; i < len; i++) { out[i] = expf(in[i] - mx); sum += out[i]; }
    for (size_t i = 0; i < len; i++) out[i] /= sum;
}

static void layernorm_f32_c(const float *in, float *out,
                              const float *g, const float *b,
                              size_t len, float eps) {
    float mean = 0;
    for (size_t i = 0; i < len; i++) mean += in[i];
    mean /= (float)len;
    float var = 0;
    for (size_t i = 0; i < len; i++) var += (in[i]-mean)*(in[i]-mean);
    var /= (float)len;
    float inv = 1.0f / sqrtf(var + eps);
    for (size_t i = 0; i < len; i++)
        out[i] = g[i] * (in[i] - mean) * inv + b[i];
}

int main(void) {
    struct timespec start, end;
    bench_result_t r;

    /* Generate test data */
    int8_t *va = malloc(VEC_SIZE);
    uint8_t *vb = malloc(VEC_SIZE);
    srand(42);
    for (int i = 0; i < VEC_SIZE; i++) {
        va[i] = (int8_t)(rand() % 256 - 128);
        vb[i] = (uint8_t)(rand() % 256);
    }

    size_t mat_elems = MAT_DIM * MAT_DIM;
    int8_t *mA = malloc(mat_elems);
    uint8_t *mB = malloc(mat_elems);
    int32_t *mC = malloc(mat_elems * sizeof(int32_t));
    for (size_t i = 0; i < mat_elems; i++) {
        mA[i] = (int8_t)(rand() % 256 - 128);
        mB[i] = (uint8_t)(rand() % 256);
    }

    int8_t *relu_data = malloc(VEC_SIZE);
    float *fdata = malloc(VEC_SIZE * sizeof(float));
    float *fdata2 = malloc(VEC_SIZE * sizeof(float));
    float *fout = malloc(VEC_SIZE * sizeof(float));
    float *gamma = malloc(VEC_SIZE * sizeof(float));
    float *beta = malloc(VEC_SIZE * sizeof(float));

    /* Initialize float data */
    for (int i = 0; i < VEC_SIZE; i++) {
        fdata[i] = (float)(rand() % 200 - 100) / 20.0f;
        gamma[i] = 1.0f;
        beta[i] = 0.0f;
    }

    printf("╔════════════════════════════════════════════════════════╗\n");
    printf("║     ML Primitives — Benchmark Suite                   ║\n");
    printf("║     INT8: dot=%d, gemm=%dx%d, relu=%d             ║\n",
           VEC_SIZE, MAT_DIM, MAT_DIM, VEC_SIZE);
    printf("║     FP32: activations=%d elements                 ║\n", VEC_SIZE);
    printf("╚════════════════════════════════════════════════════════╝\n\n");

    /* ===== dot_i8 ===== */
    printf("▸ Dot Product INT8 (%d elements)\n", VEC_SIZE);
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_32(dot_i8(va, vb, VEC_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_32(dot_i8(va, vb, VEC_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_32(dot_i8_c(va, vb, VEC_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_32(dot_i8_c(va, vb, VEC_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== gemm_i8 ===== */
    printf("▸ GEMM INT8 scalar (%dx%d)\n", MAT_DIM, MAT_DIM);
    print_separator();

    for (int i = 0; i < 10; i++)
        gemm_i8(mA, mB, mC, MAT_DIM, MAT_DIM, MAT_DIM);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < 100; i++)
        gemm_i8(mA, mB, mC, MAT_DIM, MAT_DIM, MAT_DIM);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (scalar)";
    r.ns_per_iter = time_ns(&start, &end) / 100;
    r.ops_per_sec = (double)(2UL * MAT_DIM * MAT_DIM * MAT_DIM) / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < 10; i++)
        gemm_i8_c(mA, mB, mC, MAT_DIM, MAT_DIM, MAT_DIM);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < 100; i++)
        gemm_i8_c(mA, mB, mC, MAT_DIM, MAT_DIM, MAT_DIM);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / 100;
    r.ops_per_sec = (double)(2UL * MAT_DIM * MAT_DIM * MAT_DIM) / r.ns_per_iter * 1000.0;
    print_result(&r);

#if defined(__x86_64__) || defined(_M_X64) || defined(__aarch64__)
    for (int i = 0; i < 10; i++)
        gemm_i8_simd(mA, mB, mC, MAT_DIM, MAT_DIM, MAT_DIM);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < 100; i++)
        gemm_i8_simd(mA, mB, mC, MAT_DIM, MAT_DIM, MAT_DIM);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (SIMD)";
    r.ns_per_iter = time_ns(&start, &end) / 100;
    r.ops_per_sec = (double)(2UL * MAT_DIM * MAT_DIM * MAT_DIM) / r.ns_per_iter * 1000.0;
    print_result(&r);
#endif
    printf("\n");

    /* ===== relu_i8 ===== */
    printf("▸ ReLU INT8 (%d elements)\n", VEC_SIZE);
    print_separator();

    memcpy(relu_data, va, VEC_SIZE);
    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(relu_data, va, VEC_SIZE);
        relu_i8(relu_data, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(relu_data, va, VEC_SIZE);
        relu_i8(relu_data, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    memcpy(relu_data, va, VEC_SIZE);
    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(relu_data, va, VEC_SIZE);
        relu_i8_c(relu_data, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(relu_data, va, VEC_SIZE);
        relu_i8_c(relu_data, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== sigmoid_f32 ===== */
    printf("▸ Sigmoid FP32 (%d elements)\n", VEC_SIZE);
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        sigmoid_f32(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        sigmoid_f32(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        sigmoid_f32_c(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        sigmoid_f32_c(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== silu_f32 ===== */
    printf("▸ SiLU FP32 (%d elements)\n", VEC_SIZE);
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        silu_f32(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        silu_f32(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        silu_f32_c(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        silu_f32_c(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== gelu_f32 ===== */
    printf("▸ GELU FP32 (%d elements)\n", VEC_SIZE);
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        gelu_f32(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        gelu_f32(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        gelu_f32_c(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++) {
        memcpy(fdata2, fdata, VEC_SIZE * sizeof(float));
        gelu_f32_c(fdata2, VEC_SIZE);
    }
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== softmax_f32 ===== */
    printf("▸ Softmax FP32 (%d elements)\n", VEC_SIZE);
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++)
        softmax_f32(fdata, fout, VEC_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        softmax_f32(fdata, fout, VEC_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        softmax_f32_c(fdata, fout, VEC_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        softmax_f32_c(fdata, fout, VEC_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== layernorm_f32 ===== */
    printf("▸ LayerNorm FP32 (%d elements)\n", VEC_SIZE);
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++)
        layernorm_f32(fdata, fout, gamma, beta, VEC_SIZE, 1e-5f);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        layernorm_f32(fdata, fout, gamma, beta, VEC_SIZE, 1e-5f);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        layernorm_f32_c(fdata, fout, gamma, beta, VEC_SIZE, 1e-5f);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        layernorm_f32_c(fdata, fout, gamma, beta, VEC_SIZE, 1e-5f);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.ops_per_sec = (double)VEC_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    free(va); free(vb); free(mA); free(mB); free(mC);
    free(relu_data); free(fdata); free(fdata2); free(fout);
    free(gamma); free(beta);
    return 0;
}
