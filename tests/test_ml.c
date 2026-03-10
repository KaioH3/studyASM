#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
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

/* ===== dot_i8 Tests ===== */
static void test_dot_i8(void) {
    printf("[dot_i8]\n");

    /* Simple case: 1*5 + 2*6 + 3*7 + 4*8 = 5+12+21+32 = 70 */
    int8_t a1[] = {1, 2, 3, 4};
    uint8_t b1[] = {5, 6, 7, 8};
    TEST_ASSERT_EQ_I32(dot_i8(a1, b1, 4), 70, "dot [1,2,3,4].[5,6,7,8] = 70");

    /* Negative values: (-1)*2 + (-3)*4 = -2 + (-12) = -14 */
    int8_t a2[] = {-1, -3};
    uint8_t b2[] = {2, 4};
    TEST_ASSERT_EQ_I32(dot_i8(a2, b2, 2), -14, "dot [-1,-3].[2,4] = -14");

    /* Empty */
    TEST_ASSERT_EQ_I32(dot_i8(a1, b1, 0), 0, "dot empty = 0");

    /* Single element */
    int8_t a3[] = {127};
    uint8_t b3[] = {2};
    TEST_ASSERT_EQ_I32(dot_i8(a3, b3, 1), 254, "dot [127].[2] = 254");

    /* Larger vector (32 elements for SIMD path) */
    int8_t a4[32];
    uint8_t b4[32];
    int32_t expected = 0;
    for (int i = 0; i < 32; i++) {
        a4[i] = (int8_t)(i - 16);    /* -16 to 15 */
        b4[i] = (uint8_t)(i + 1);    /* 1 to 32 */
        expected += (int32_t)a4[i] * (int32_t)b4[i];
    }
    TEST_ASSERT_EQ_I32(dot_i8(a4, b4, 32), expected, "dot 32-element vector");

    /* 33 elements (tests SIMD + scalar remainder) */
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

    /* Basic test */
    int8_t data1[] = {-3, -1, 0, 5, 127};
    relu_i8(data1, 5);
    TEST_ASSERT_EQ_I8(data1[0], 0, "relu(-3) = 0");
    TEST_ASSERT_EQ_I8(data1[1], 0, "relu(-1) = 0");
    TEST_ASSERT_EQ_I8(data1[2], 0, "relu(0) = 0");
    TEST_ASSERT_EQ_I8(data1[3], 5, "relu(5) = 5");
    TEST_ASSERT_EQ_I8(data1[4], 127, "relu(127) = 127");

    /* All negative */
    int8_t data2[] = {-128, -64, -32, -1};
    relu_i8(data2, 4);
    for (int i = 0; i < 4; i++)
        TEST_ASSERT_EQ_I8(data2[i], 0, "relu(negative) = 0");

    /* All positive */
    int8_t data3[] = {1, 50, 100, 127};
    int8_t orig3[] = {1, 50, 100, 127};
    relu_i8(data3, 4);
    for (int i = 0; i < 4; i++)
        TEST_ASSERT_EQ_I8(data3[i], orig3[i], "relu(positive) unchanged");

    /* Empty */
    int8_t data4 = -5;
    relu_i8(&data4, 0);
    TEST_ASSERT_EQ_I8(data4, -5, "relu empty unchanged");

    /* 32+ elements (SIMD path) */
    int8_t data5[64];
    for (int i = 0; i < 64; i++)
        data5[i] = (int8_t)(i - 32); /* -32 to 31 */
    relu_i8(data5, 64);
    for (int i = 0; i < 64; i++) {
        int8_t expected = (int8_t)(i - 32);
        if (expected < 0) expected = 0;
        TEST_ASSERT_EQ_I8(data5[i], expected, "relu 64-element SIMD");
    }
}

/* ===== gemm_i8 Tests ===== */
static void test_gemm_i8(void) {
    printf("[gemm_i8]\n");

    /* 2×3 × 3×2 = 2×2 matrix multiply */
    /* A = [[1,2,3],[4,5,6]] (2×3, row-major) */
    /* B = [[7,8],[9,10],[11,12]] (3×2, row-major) */
    /* C = A×B = [[1*7+2*9+3*11, 1*8+2*10+3*12], [4*7+5*9+6*11, 4*8+5*10+6*12]]
           = [[58,64],[139,154]] */
    int8_t A[] = {1, 2, 3, 4, 5, 6};
    uint8_t B[] = {7, 8, 9, 10, 11, 12};
    int32_t C[4] = {0};
    gemm_i8(A, B, C, 2, 2, 3);
    TEST_ASSERT_EQ_I32(C[0], 58,  "gemm C[0][0] = 58");
    TEST_ASSERT_EQ_I32(C[1], 64,  "gemm C[0][1] = 64");
    TEST_ASSERT_EQ_I32(C[2], 139, "gemm C[1][0] = 139");
    TEST_ASSERT_EQ_I32(C[3], 154, "gemm C[1][1] = 154");

    /* 1×4 × 4×1 = 1×1 (dot product) */
    int8_t A2[] = {1, 2, 3, 4};
    uint8_t B2[] = {5, 6, 7, 8};
    int32_t C2 = 0;
    gemm_i8(A2, B2, &C2, 1, 1, 4);
    TEST_ASSERT_EQ_I32(C2, 70, "gemm 1x4 * 4x1 = dot product = 70");

    /* Identity-like: 2×2 × 2×2 with identity-ish values */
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

    /* 2×3 × 3×2 = 2×2 (same as scalar test) */
    int8_t A1[] = {1, 2, 3, 4, 5, 6};
    uint8_t B1[] = {7, 8, 9, 10, 11, 12};
    int32_t C1[4] = {0};
    gemm_i8_simd(A1, B1, C1, 2, 2, 3);
    TEST_ASSERT_EQ_I32(C1[0], 58,  "simd gemm C[0][0] = 58");
    TEST_ASSERT_EQ_I32(C1[1], 64,  "simd gemm C[0][1] = 64");
    TEST_ASSERT_EQ_I32(C1[2], 139, "simd gemm C[1][0] = 139");
    TEST_ASSERT_EQ_I32(C1[3], 154, "simd gemm C[1][1] = 154");

    /* 1×4 × 4×1 = 1×1 (dot product) */
    int8_t A2[] = {1, 2, 3, 4};
    uint8_t B2[] = {5, 6, 7, 8};
    int32_t C2 = 0;
    gemm_i8_simd(A2, B2, &C2, 1, 1, 4);
    TEST_ASSERT_EQ_I32(C2, 70, "simd gemm 1x4 * 4x1 = 70");

    /* Identity-like 2×2 */
    int8_t A3[] = {1, 0, 0, 1};
    uint8_t B3[] = {5, 6, 7, 8};
    int32_t C3[4] = {0};
    gemm_i8_simd(A3, B3, C3, 2, 2, 2);
    TEST_ASSERT_EQ_I32(C3[0], 5, "simd gemm identity C[0][0]");
    TEST_ASSERT_EQ_I32(C3[1], 6, "simd gemm identity C[0][1]");
    TEST_ASSERT_EQ_I32(C3[2], 7, "simd gemm identity C[1][0]");
    TEST_ASSERT_EQ_I32(C3[3], 8, "simd gemm identity C[1][1]");

    /* Larger matrix: 4×16 × 16×12 = 4×12 (exercises SIMD path fully)
       x86_64 AVX2: 12 columns = 1 SIMD iter (8) + scalar cleanup (4)
       AArch64 NEON: 12 columns = 3 SIMD iters (4+4+4) */
    int8_t A4[4 * 16];
    uint8_t B4[16 * 12];
    int32_t C4[4 * 12];
    int32_t C4_ref[4 * 12];

    srand(12345);
    for (int i = 0; i < 4 * 16; i++)
        A4[i] = (int8_t)(rand() % 256 - 128);
    for (int i = 0; i < 16 * 12; i++)
        B4[i] = (uint8_t)(rand() % 256);

    /* Compute reference with scalar gemm_i8 */
    gemm_i8(A4, B4, C4_ref, 4, 12, 16);
    gemm_i8_simd(A4, B4, C4, 4, 12, 16);

    int simd_large_ok = 1;
    for (int i = 0; i < 4 * 12; i++) {
        if (C4[i] != C4_ref[i]) {
            simd_large_ok = 0;
            printf("  FAIL: simd gemm 4x16*16x12 mismatch at [%d]: "
                   "got %d, expected %d\n", i, C4[i], C4_ref[i]);
            break;
        }
    }
    tests_run++;
    if (simd_large_ok) tests_passed++;
    else tests_failed++;

    /* 8×8 × 8×8 — perfect SIMD alignment for AVX2 */
    int8_t A5[64];
    uint8_t B5[64];
    int32_t C5[64], C5_ref[64];
    for (int i = 0; i < 64; i++) {
        A5[i] = (int8_t)(i % 11 - 5);
        B5[i] = (uint8_t)(i % 13 + 1);
    }
    gemm_i8(A5, B5, C5_ref, 8, 8, 8);
    gemm_i8_simd(A5, B5, C5, 8, 8, 8);

    int simd_8x8_ok = 1;
    for (int i = 0; i < 64; i++) {
        if (C5[i] != C5_ref[i]) {
            simd_8x8_ok = 0;
            printf("  FAIL: simd gemm 8x8 mismatch at [%d]: "
                   "got %d, expected %d\n", i, C5[i], C5_ref[i]);
            break;
        }
    }
    tests_run++;
    if (simd_8x8_ok) tests_passed++;
    else tests_failed++;

    /* Negative A values with large unsigned B */
    int8_t A6[] = {-128, -1, -128, -1};
    uint8_t B6[] = {255, 255, 255, 255};
    int32_t C6[4] = {0};
    int32_t C6_ref[4] = {0};
    gemm_i8(A6, B6, C6_ref, 2, 2, 2);
    gemm_i8_simd(A6, B6, C6, 2, 2, 2);
    TEST_ASSERT_EQ_I32(C6[0], C6_ref[0], "simd gemm neg×large C[0][0]");
    TEST_ASSERT_EQ_I32(C6[1], C6_ref[1], "simd gemm neg×large C[0][1]");
    TEST_ASSERT_EQ_I32(C6[2], C6_ref[2], "simd gemm neg×large C[1][0]");
    TEST_ASSERT_EQ_I32(C6[3], C6_ref[3], "simd gemm neg×large C[1][1]");
}
#endif

int main(void) {
    printf("=== ML Primitives Tests ===\n\n");

    test_dot_i8();
    test_relu_i8();
    test_gemm_i8();
#if defined(__x86_64__) || defined(_M_X64) || defined(__aarch64__)
    test_gemm_i8_simd();
#endif

    printf("\n=== Results: %d/%d passed", tests_passed, tests_run);
    if (tests_failed > 0)
        printf(", %d FAILED", tests_failed);
    printf(" ===\n");

    return tests_failed > 0 ? 1 : 0;
}
