#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "ct.h"

static int tests_run = 0;
static int tests_passed = 0;
static int tests_failed = 0;

#define TEST_ASSERT_EQ_U64(a, b, msg) do { \
    uint64_t _a = (a), _b = (b); \
    tests_run++; \
    if (_a == _b) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got 0x%lx, expected 0x%lx (line %d)\n", \
               msg, (unsigned long)_a, (unsigned long)_b, __LINE__); \
    } \
} while (0)

#define TEST_ASSERT_EQ_MEM(a, b, n, msg) do { \
    tests_run++; \
    if (memcmp((a), (b), (n)) == 0) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s (line %d)\n", msg, __LINE__); \
    } \
} while (0)

/* ===== ct_select_u64 ===== */
static void test_ct_select_u64(void) {
    printf("[ct_select_u64]\n");
    TEST_ASSERT_EQ_U64(ct_select_u64(10, 20, 0), 10, "flag=0 returns a");
    TEST_ASSERT_EQ_U64(ct_select_u64(10, 20, 1), 20, "flag=1 returns b");
    TEST_ASSERT_EQ_U64(ct_select_u64(0, 0xFFFFFFFFFFFFFFFFULL, 0), 0,
                        "flag=0 with extremes");
    TEST_ASSERT_EQ_U64(ct_select_u64(0, 0xFFFFFFFFFFFFFFFFULL, 1),
                        0xFFFFFFFFFFFFFFFFULL, "flag=1 with extremes");
    TEST_ASSERT_EQ_U64(ct_select_u64(42, 99, 0), 42, "flag=0 distinct values");
    TEST_ASSERT_EQ_U64(ct_select_u64(42, 99, 1), 99, "flag=1 distinct values");
}

/* ===== ct_is_zero ===== */
static void test_ct_is_zero(void) {
    printf("[ct_is_zero]\n");
    TEST_ASSERT_EQ_U64(ct_is_zero(0), 1, "zero returns 1");
    TEST_ASSERT_EQ_U64(ct_is_zero(1), 0, "one returns 0");
    TEST_ASSERT_EQ_U64(ct_is_zero(42), 0, "42 returns 0");
    TEST_ASSERT_EQ_U64(ct_is_zero(0xFFFFFFFFFFFFFFFFULL), 0, "max returns 0");
}

/* ===== ct_eq ===== */
static void test_ct_eq(void) {
    printf("[ct_eq]\n");
    TEST_ASSERT_EQ_U64(ct_eq((const uint8_t *)"abc",
                              (const uint8_t *)"abc", 3), 1, "equal strings");
    TEST_ASSERT_EQ_U64(ct_eq((const uint8_t *)"abc",
                              (const uint8_t *)"abd", 3), 0, "diff last byte");
    TEST_ASSERT_EQ_U64(ct_eq((const uint8_t *)"abc",
                              (const uint8_t *)"xbc", 3), 0, "diff first byte");
    TEST_ASSERT_EQ_U64(ct_eq((const uint8_t *)"",
                              (const uint8_t *)"", 0), 1, "empty equal");

    uint8_t a[256], b[256];
    memset(a, 0xAA, 256);
    memset(b, 0xAA, 256);
    TEST_ASSERT_EQ_U64(ct_eq(a, b, 256), 1, "256 bytes equal");
    b[128] = 0xBB;
    TEST_ASSERT_EQ_U64(ct_eq(a, b, 256), 0, "256 bytes diff in middle");
}

/* ===== ct_select_buf ===== */
static void test_ct_select_buf(void) {
    printf("[ct_select_buf]\n");
    uint8_t a[] = {0x11, 0x22, 0x33, 0x44};
    uint8_t b[] = {0xAA, 0xBB, 0xCC, 0xDD};
    uint8_t out[4];

    ct_select_buf(out, a, b, 4, 0);
    TEST_ASSERT_EQ_MEM(out, a, 4, "flag=0 selects a");

    ct_select_buf(out, a, b, 4, 1);
    TEST_ASSERT_EQ_MEM(out, b, 4, "flag=1 selects b");

    /* Empty buffer */
    ct_select_buf(out, a, b, 0, 1);
    TEST_ASSERT_EQ_MEM(out, b, 4, "len=0 no change");
}

/* ===== ct_lookup ===== */
static void test_ct_lookup(void) {
    printf("[ct_lookup]\n");

    /* Table of 256 entries, 4 bytes each */
    uint8_t table[256 * 4];
    for (int i = 0; i < 256; i++) {
        table[i * 4 + 0] = (uint8_t)i;
        table[i * 4 + 1] = (uint8_t)(i ^ 0xFF);
        table[i * 4 + 2] = (uint8_t)(i * 3);
        table[i * 4 + 3] = (uint8_t)(i + 0x80);
    }

    uint8_t out[4];
    uint8_t expected[4];

    /* Lookup entry 0 */
    ct_lookup(out, table, 0, 256, 4);
    expected[0] = 0; expected[1] = 0xFF; expected[2] = 0; expected[3] = 0x80;
    TEST_ASSERT_EQ_MEM(out, expected, 4, "lookup index 0");

    /* Lookup entry 42 */
    ct_lookup(out, table, 42, 256, 4);
    expected[0] = 42; expected[1] = 42 ^ 0xFF;
    expected[2] = (42 * 3) & 0xFF; expected[3] = (42 + 0x80) & 0xFF;
    TEST_ASSERT_EQ_MEM(out, expected, 4, "lookup index 42");

    /* Lookup entry 255 */
    ct_lookup(out, table, 255, 256, 4);
    expected[0] = 255; expected[1] = 0;
    expected[2] = (255 * 3) & 0xFF; expected[3] = (255 + 0x80) & 0xFF;
    TEST_ASSERT_EQ_MEM(out, expected, 4, "lookup index 255");
}

/* ===== ct_is_negative ===== */
static void test_ct_is_negative(void) {
    printf("[ct_is_negative]\n");
    TEST_ASSERT_EQ_U64(ct_is_negative(0), 0, "zero not negative");
    TEST_ASSERT_EQ_U64(ct_is_negative(1), 0, "positive not negative");
    TEST_ASSERT_EQ_U64(ct_is_negative(-1), 1, "-1 is negative");
    TEST_ASSERT_EQ_U64(ct_is_negative(-42), 1, "-42 is negative");
    TEST_ASSERT_EQ_U64(ct_is_negative((int64_t)0x8000000000000000ULL), 1,
                        "INT64_MIN is negative");
    TEST_ASSERT_EQ_U64(ct_is_negative(0x7FFFFFFFFFFFFFFFLL), 0,
                        "INT64_MAX not negative");
}

int main(void) {
    printf("=== Constant-Time Primitives Tests ===\n\n");

    test_ct_select_u64();
    test_ct_is_zero();
    test_ct_eq();
    test_ct_select_buf();
    test_ct_lookup();
    test_ct_is_negative();

    printf("\n=== Results: %d/%d passed", tests_passed, tests_run);
    if (tests_failed > 0)
        printf(", %d FAILED", tests_failed);
    printf(" ===\n");

    return tests_failed > 0 ? 1 : 0;
}
