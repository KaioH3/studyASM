#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include "ml.h"

static int tests_run = 0;
static int tests_passed = 0;
static int tests_failed = 0;

#define TEST_ASSERT_EQ_I32(a, b, msg) do { \
    int32_t _a = (a), _b = (b); \
    tests_run++; \
    if (_a == _b) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got %d, expected %d (line %d)\n", \
               msg, _a, _b, __LINE__); \
    } \
} while (0)

#define TEST_ASSERT_EQ_I8(a, b, msg) do { \
    int8_t _a = (a), _b = (b); \
    tests_run++; \
    if (_a == _b) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got %d, expected %d (line %d)\n", \
               msg, (int)_a, (int)_b, __LINE__); \
    } \
} while (0)

#define TEST_ASSERT_NEAR_F32(a, b, tol, msg) do { \
    float _a = (a), _b = (b); \
    tests_run++; \
    if (fabsf(_a - _b) <= (tol)) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got %.8f, expected %.8f, diff %.2e (line %d)\n", \
               msg, _a, _b, fabsf(_a - _b), __LINE__); \
    } \
} while (0)

/* Reference C implementations for float ops */
static float sigmoid_ref(float x) {
    return 1.0f / (1.0f + expf(-x));
}

static float silu_ref(float x) {
    return x * sigmoid_ref(x);
}

static float gelu_ref(float x) {
    float t = x + 0.044715f * x * x * x;
    float a = 1.5957691216f * t;
    return x * sigmoid_ref(a);
}

/* ===== dot_i8 Tests ===== */
static void test_dot_i8(void) {
    printf("[dot_i8]\n");

    int8_t a1[] = {1, 2, 3, 4};
    uint8_t b1[] = {5, 6, 7, 8};
    TEST_ASSERT_EQ_I32(dot_i8(a1, b1, 4), 70, "dot [1,2,3,4].[5,6,7,8] = 70");

    int8_t a2[] = {-1, -3};
    uint8_t b2[] = {2, 4};
    TEST_ASSERT_EQ_I32(dot_i8(a2, b2, 2), -14, "dot [-1,-3].[2,4] = -14");

    TEST_ASSERT_EQ_I32(dot_i8(a1, b1, 0), 0, "dot empty = 0");

    int8_t a3[] = {127};
    uint8_t b3[] = {2};
    TEST_ASSERT_EQ_I32(dot_i8(a3, b3, 1), 254, "dot [127].[2] = 254");

    int8_t a4[32];
    uint8_t b4[32];
    int32_t expected = 0;
    for (int i = 0; i < 32; i++) {
        a4[i] = (int8_t)(i - 16);
        b4[i] = (uint8_t)(i + 1);
        expected += (int32_t)a4[i] * (int32_t)b4[i];
    }
    TEST_ASSERT_EQ_I32(dot_i8(a4, b4, 32), expected, "dot 32-element vector");

    int8_t a5[33];
    uint8_t b5[33];
    expected = 0;
    for (int i = 0; i < 33; i++) {
        a5[i] = (int8_t)(i % 10);
        b5[i] = (uint8_t)(i % 7 + 1);
        expected += (int32_t)a5[i] * (int32_t)b5[i];
    }
    TEST_ASSERT_EQ_I32(dot_i8(a5, b5, 33), expected, "dot 33-element (SIMD+remainder)");
}

/* ===== relu_i8 Tests ===== */
static void test_relu_i8(void) {
    printf("[relu_i8]\n");

    int8_t data1[] = {-3, -1, 0, 5, 127};
    relu_i8(data1, 5);
    TEST_ASSERT_EQ_I8(data1[0], 0, "relu(-3) = 0");
    TEST_ASSERT_EQ_I8(data1[1], 0, "relu(-1) = 0");
    TEST_ASSERT_EQ_I8(data1[2], 0, "relu(0) = 0");
    TEST_ASSERT_EQ_I8(data1[3], 5, "relu(5) = 5");
    TEST_ASSERT_EQ_I8(data1[4], 127, "relu(127) = 127");

    int8_t data2[] = {-128, -64, -32, -1};
    relu_i8(data2, 4);
    for (int i = 0; i < 4; i++)
        TEST_ASSERT_EQ_I8(data2[i], 0, "relu(negative) = 0");

    int8_t data3[] = {1, 50, 100, 127};
    int8_t orig3[] = {1, 50, 100, 127};
    relu_i8(data3, 4);
    for (int i = 0; i < 4; i++)
        TEST_ASSERT_EQ_I8(data3[i], orig3[i], "relu(positive) unchanged");

    int8_t data4 = -5;
    relu_i8(&data4, 0);
    TEST_ASSERT_EQ_I8(data4, -5, "relu empty unchanged");

    int8_t data5[64];
    for (int i = 0; i < 64; i++)
        data5[i] = (int8_t)(i - 32);
    relu_i8(data5, 64);
    for (int i = 0; i < 64; i++) {
        int8_t exp_val = (int8_t)(i - 32);
        if (exp_val < 0) exp_val = 0;
        TEST_ASSERT_EQ_I8(data5[i], exp_val, "relu 64-element SIMD");
    }
}

/* ===== gemm_i8 Tests ===== */
static void test_gemm_i8(void) {
    printf("[gemm_i8]\n");

    int8_t A[] = {1, 2, 3, 4, 5, 6};
    uint8_t B[] = {7, 8, 9, 10, 11, 12};
    int32_t C[4] = {0};
    gemm_i8(A, B, C, 2, 2, 3);
    TEST_ASSERT_EQ_I32(C[0], 58,  "gemm C[0][0] = 58");
    TEST_ASSERT_EQ_I32(C[1], 64,  "gemm C[0][1] = 64");
    TEST_ASSERT_EQ_I32(C[2], 139, "gemm C[1][0] = 139");
    TEST_ASSERT_EQ_I32(C[3], 154, "gemm C[1][1] = 154");

    int8_t A2[] = {1, 2, 3, 4};
    uint8_t B2[] = {5, 6, 7, 8};
    int32_t C2 = 0;
    gemm_i8(A2, B2, &C2, 1, 1, 4);
    TEST_ASSERT_EQ_I32(C2, 70, "gemm 1x4 * 4x1 = dot product = 70");

    int8_t A3[] = {1, 0, 0, 1};
    uint8_t B3[] = {5, 6, 7, 8};
    int32_t C3[4] = {0};
    gemm_i8(A3, B3, C3, 2, 2, 2);
    TEST_ASSERT_EQ_I32(C3[0], 5, "gemm identity C[0][0]");
    TEST_ASSERT_EQ_I32(C3[1], 6, "gemm identity C[0][1]");
    TEST_ASSERT_EQ_I32(C3[2], 7, "gemm identity C[1][0]");
    TEST_ASSERT_EQ_I32(C3[3], 8, "gemm identity C[1][1]");
}

/* ===== gemm_i8_simd Tests ===== */
#if defined(__x86_64__) || defined(_M_X64) || defined(__aarch64__)
static void test_gemm_i8_simd(void) {
    printf("[gemm_i8_simd]\n");

    int8_t A1[] = {1, 2, 3, 4, 5, 6};
    uint8_t B1[] = {7, 8, 9, 10, 11, 12};
    int32_t C1[4] = {0};
    gemm_i8_simd(A1, B1, C1, 2, 2, 3);
    TEST_ASSERT_EQ_I32(C1[0], 58,  "simd gemm C[0][0] = 58");
    TEST_ASSERT_EQ_I32(C1[1], 64,  "simd gemm C[0][1] = 64");
    TEST_ASSERT_EQ_I32(C1[2], 139, "simd gemm C[1][0] = 139");
    TEST_ASSERT_EQ_I32(C1[3], 154, "simd gemm C[1][1] = 154");

    int8_t A2[] = {1, 2, 3, 4};
    uint8_t B2[] = {5, 6, 7, 8};
    int32_t C2 = 0;
    gemm_i8_simd(A2, B2, &C2, 1, 1, 4);
    TEST_ASSERT_EQ_I32(C2, 70, "simd gemm 1x4 * 4x1 = 70");

    int8_t A3[] = {1, 0, 0, 1};
    uint8_t B3[] = {5, 6, 7, 8};
    int32_t C3[4] = {0};
    gemm_i8_simd(A3, B3, C3, 2, 2, 2);
    TEST_ASSERT_EQ_I32(C3[0], 5, "simd gemm identity C[0][0]");
    TEST_ASSERT_EQ_I32(C3[1], 6, "simd gemm identity C[0][1]");
    TEST_ASSERT_EQ_I32(C3[2], 7, "simd gemm identity C[1][0]");
    TEST_ASSERT_EQ_I32(C3[3], 8, "simd gemm identity C[1][1]");

    /* Larger: 4×16 × 16×12 */
    int8_t A4[4 * 16];
    uint8_t B4[16 * 12];
    int32_t C4[4 * 12], C4_ref[4 * 12];
    srand(12345);
    for (int i = 0; i < 4 * 16; i++) A4[i] = (int8_t)(rand() % 256 - 128);
    for (int i = 0; i < 16 * 12; i++) B4[i] = (uint8_t)(rand() % 256);
    gemm_i8(A4, B4, C4_ref, 4, 12, 16);
    gemm_i8_simd(A4, B4, C4, 4, 12, 16);
    int ok = 1;
    for (int i = 0; i < 48; i++) { if (C4[i] != C4_ref[i]) { ok = 0; break; } }
    tests_run++; if (ok) tests_passed++; else { tests_failed++; printf("  FAIL: simd gemm 4x16*16x12\n"); }

    /* 8×8 aligned */
    int8_t A5[64]; uint8_t B5[64]; int32_t C5[64], C5_ref[64];
    for (int i = 0; i < 64; i++) { A5[i] = (int8_t)(i%11-5); B5[i] = (uint8_t)(i%13+1); }
    gemm_i8(A5, B5, C5_ref, 8, 8, 8);
    gemm_i8_simd(A5, B5, C5, 8, 8, 8);
    ok = 1;
    for (int i = 0; i < 64; i++) { if (C5[i] != C5_ref[i]) { ok = 0; break; } }
    tests_run++; if (ok) tests_passed++; else { tests_failed++; printf("  FAIL: simd gemm 8x8\n"); }

    /* Negative×large */
    int8_t A6[] = {-128, -1, -128, -1};
    uint8_t B6[] = {255, 255, 255, 255};
    int32_t C6[4] = {0}, C6_ref[4] = {0};
    gemm_i8(A6, B6, C6_ref, 2, 2, 2);
    gemm_i8_simd(A6, B6, C6, 2, 2, 2);
    TEST_ASSERT_EQ_I32(C6[0], C6_ref[0], "simd gemm neg×large C[0][0]");
    TEST_ASSERT_EQ_I32(C6[1], C6_ref[1], "simd gemm neg×large C[0][1]");
    TEST_ASSERT_EQ_I32(C6[2], C6_ref[2], "simd gemm neg×large C[1][0]");
    TEST_ASSERT_EQ_I32(C6[3], C6_ref[3], "simd gemm neg×large C[1][1]");
}
#endif

/* ===== sigmoid_f32 Tests ===== */
static void test_sigmoid_f32(void) {
    printf("[sigmoid_f32]\n");
    float tol = 1e-5f;

    /* Known values */
    float d1[] = {0.0f};
    sigmoid_f32(d1, 1);
    TEST_ASSERT_NEAR_F32(d1[0], 0.5f, tol, "sigmoid(0) = 0.5");

    float d2[] = {-100.0f};
    sigmoid_f32(d2, 1);
    TEST_ASSERT_NEAR_F32(d2[0], 0.0f, tol, "sigmoid(-100) ≈ 0");

    float d3[] = {100.0f};
    sigmoid_f32(d3, 1);
    TEST_ASSERT_NEAR_F32(d3[0], 1.0f, tol, "sigmoid(100) ≈ 1");

    /* Multiple values */
    float d4[] = {-2.0f, -1.0f, 0.0f, 1.0f, 2.0f, 3.0f, -3.0f, 5.0f};
    float ref4[8];
    for (int i = 0; i < 8; i++) ref4[i] = sigmoid_ref(d4[i]);
    sigmoid_f32(d4, 8);
    for (int i = 0; i < 8; i++)
        TEST_ASSERT_NEAR_F32(d4[i], ref4[i], tol, "sigmoid 8-elem SIMD");

    /* 11 elements (SIMD + remainder) */
    float d5[11];
    float ref5[11];
    for (int i = 0; i < 11; i++) {
        d5[i] = (float)(i - 5) * 0.7f;
        ref5[i] = sigmoid_ref(d5[i]);
    }
    sigmoid_f32(d5, 11);
    for (int i = 0; i < 11; i++)
        TEST_ASSERT_NEAR_F32(d5[i], ref5[i], tol, "sigmoid 11-elem remainder");
}

/* ===== silu_f32 Tests ===== */
static void test_silu_f32(void) {
    printf("[silu_f32]\n");
    float tol = 1e-5f;

    float d1[] = {0.0f};
    silu_f32(d1, 1);
    TEST_ASSERT_NEAR_F32(d1[0], 0.0f, tol, "silu(0) = 0");

    float d2[] = {-2.0f, -1.0f, 0.0f, 1.0f, 2.0f, 3.0f, -3.0f, 5.0f};
    float ref2[8];
    for (int i = 0; i < 8; i++) ref2[i] = silu_ref(d2[i]);
    silu_f32(d2, 8);
    for (int i = 0; i < 8; i++)
        TEST_ASSERT_NEAR_F32(d2[i], ref2[i], tol, "silu 8-elem SIMD");

    /* 9 elements */
    float d3[9];
    float ref3[9];
    for (int i = 0; i < 9; i++) {
        d3[i] = (float)(i - 4) * 1.5f;
        ref3[i] = silu_ref(d3[i]);
    }
    silu_f32(d3, 9);
    for (int i = 0; i < 9; i++)
        TEST_ASSERT_NEAR_F32(d3[i], ref3[i], tol, "silu 9-elem remainder");
}

/* ===== gelu_f32 Tests ===== */
static void test_gelu_f32(void) {
    printf("[gelu_f32]\n");
    float tol = 1e-4f;  /* slightly looser for gelu (compound approx) */

    float d1[] = {0.0f};
    gelu_f32(d1, 1);
    TEST_ASSERT_NEAR_F32(d1[0], 0.0f, tol, "gelu(0) = 0");

    float d2[] = {-2.0f, -1.0f, 0.0f, 1.0f, 2.0f, 3.0f, -3.0f, 5.0f};
    float ref2[8];
    for (int i = 0; i < 8; i++) ref2[i] = gelu_ref(d2[i]);
    gelu_f32(d2, 8);
    for (int i = 0; i < 8; i++)
        TEST_ASSERT_NEAR_F32(d2[i], ref2[i], tol, "gelu 8-elem SIMD");

    /* 10 elements */
    float d3[10];
    float ref3[10];
    for (int i = 0; i < 10; i++) {
        d3[i] = (float)(i - 5) * 0.8f;
        ref3[i] = gelu_ref(d3[i]);
    }
    gelu_f32(d3, 10);
    for (int i = 0; i < 10; i++)
        TEST_ASSERT_NEAR_F32(d3[i], ref3[i], tol, "gelu 10-elem remainder");
}

/* ===== softmax_f32 Tests ===== */
static void test_softmax_f32(void) {
    printf("[softmax_f32]\n");
    float tol = 1e-5f;

    /* Uniform input → uniform output */
    float in1[] = {1.0f, 1.0f, 1.0f, 1.0f};
    float out1[4];
    softmax_f32(in1, out1, 4);
    for (int i = 0; i < 4; i++)
        TEST_ASSERT_NEAR_F32(out1[i], 0.25f, tol, "softmax uniform = 0.25");

    /* Sum to 1 */
    float in2[] = {1.0f, 2.0f, 3.0f, 4.0f, 0.5f, -1.0f, -2.0f, 3.5f};
    float out2[8];
    softmax_f32(in2, out2, 8);
    float sum = 0;
    for (int i = 0; i < 8; i++) sum += out2[i];
    TEST_ASSERT_NEAR_F32(sum, 1.0f, tol, "softmax sum = 1.0");

    /* All positive, monotone */
    tests_run++;
    if (out2[3] > out2[2] && out2[2] > out2[1] && out2[1] > out2[0]) {
        tests_passed++;
    } else {
        tests_failed++;
        printf("  FAIL: softmax monotone order (line %d)\n", __LINE__);
    }

    /* Large values (numerical stability) */
    float in3[] = {1000.0f, 1001.0f, 1002.0f};
    float out3[3];
    softmax_f32(in3, out3, 3);
    float sum3 = out3[0] + out3[1] + out3[2];
    TEST_ASSERT_NEAR_F32(sum3, 1.0f, tol, "softmax large values sum = 1.0");

    /* 10 elements (remainder path) */
    float in4[10], out4[10];
    for (int i = 0; i < 10; i++) in4[i] = (float)i * 0.5f;
    softmax_f32(in4, out4, 10);
    float sum4 = 0;
    for (int i = 0; i < 10; i++) sum4 += out4[i];
    TEST_ASSERT_NEAR_F32(sum4, 1.0f, tol, "softmax 10-elem sum = 1.0");
}

/* ===== layernorm_f32 Tests ===== */
static void test_layernorm_f32(void) {
    printf("[layernorm_f32]\n");
    float tol = 1e-4f;

    /* Simple: gamma=1, beta=0 → standard normalize */
    float in1[] = {1.0f, 2.0f, 3.0f, 4.0f};
    float out1[4];
    float gamma1[] = {1.0f, 1.0f, 1.0f, 1.0f};
    float beta1[] = {0.0f, 0.0f, 0.0f, 0.0f};
    layernorm_f32(in1, out1, gamma1, beta1, 4, 1e-5f);

    /* Mean should be ~0 after normalization */
    float mean = 0;
    for (int i = 0; i < 4; i++) mean += out1[i];
    mean /= 4.0f;
    TEST_ASSERT_NEAR_F32(mean, 0.0f, tol, "layernorm mean ≈ 0");

    /* Variance should be ~1 */
    float var = 0;
    for (int i = 0; i < 4; i++) var += out1[i] * out1[i];
    var /= 4.0f;
    TEST_ASSERT_NEAR_F32(var, 1.0f, 0.01f, "layernorm var ≈ 1");

    /* With gamma=2, beta=1 */
    float gamma2[] = {2.0f, 2.0f, 2.0f, 2.0f};
    float beta2[] = {1.0f, 1.0f, 1.0f, 1.0f};
    float out2[4];
    layernorm_f32(in1, out2, gamma2, beta2, 4, 1e-5f);
    for (int i = 0; i < 4; i++)
        TEST_ASSERT_NEAR_F32(out2[i], 2.0f * out1[i] + 1.0f, tol, "layernorm gamma=2 beta=1");

    /* 10 elements (remainder path) */
    float in3[10], out3[10], g3[10], b3[10];
    for (int i = 0; i < 10; i++) {
        in3[i] = (float)i;
        g3[i] = 1.0f;
        b3[i] = 0.0f;
    }
    layernorm_f32(in3, out3, g3, b3, 10, 1e-5f);
    float mean3 = 0;
    for (int i = 0; i < 10; i++) mean3 += out3[i];
    mean3 /= 10.0f;
    TEST_ASSERT_NEAR_F32(mean3, 0.0f, tol, "layernorm 10-elem mean ≈ 0");
}

int main(void) {
    printf("=== ML Primitives Tests ===\n\n");

    test_dot_i8();
    test_relu_i8();
    test_gemm_i8();
#if defined(__x86_64__) || defined(_M_X64) || defined(__aarch64__)
    test_gemm_i8_simd();
#endif
    test_sigmoid_f32();
    test_silu_f32();
    test_gelu_f32();
    test_softmax_f32();
    test_layernorm_f32();

    printf("\n=== Results: %d/%d passed", tests_passed, tests_run);
    if (tests_failed > 0)
        printf(", %d FAILED", tests_failed);
    printf(" ===\n");

    return tests_failed > 0 ? 1 : 0;
}
