#include <stdio.h>
#include <stdint.h>
#include "cpudetect.h"

static int tests_run = 0;
static int tests_passed = 0;
static int tests_failed = 0;

#define TEST_ASSERT(cond, msg) do { \
    tests_run++; \
    if (cond) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s (line %d)\n", msg, __LINE__); \
    } \
} while (0)

int main(void) {
    printf("=== CPU Feature Detection Tests ===\n\n");

    printf("[cpudetect]\n");

    /* All detection functions must return 0 or 1 */
    uint32_t sse42 = cpu_has_sse42();
    TEST_ASSERT(sse42 == 0 || sse42 == 1, "cpu_has_sse42 returns 0 or 1");

    uint32_t avx2 = cpu_has_avx2();
    TEST_ASSERT(avx2 == 0 || avx2 == 1, "cpu_has_avx2 returns 0 or 1");

    uint32_t aesni = cpu_has_aesni();
    TEST_ASSERT(aesni == 0 || aesni == 1, "cpu_has_aesni returns 0 or 1");

    uint32_t sha = cpu_has_sha();
    TEST_ASSERT(sha == 0 || sha == 1, "cpu_has_sha returns 0 or 1");

    uint32_t vnni = cpu_has_vnni();
    TEST_ASSERT(vnni == 0 || vnni == 1, "cpu_has_vnni returns 0 or 1");

    /* Print detected features */
    printf("\n  Detected features:\n");
    cpu_print_features();

    /* On x86_64 host, at minimum SSE4.2 should be available (virtually all modern x86) */
#if defined(__x86_64__) || defined(_M_X64)
    /* Don't assert — some old CPUs may lack it, but print a note */
    if (!sse42) printf("  NOTE: SSE4.2 not detected (unusual for modern x86_64)\n");
#endif

    /* Consistency check: AVX2 implies SSE4.2 */
    if (avx2) {
        TEST_ASSERT(sse42, "AVX2 implies SSE4.2");
    } else {
        tests_run++;
        tests_passed++; /* skip when AVX2 not present */
    }

    /* Consistency check: AVX-VNNI implies AVX2 */
    if (vnni) {
        TEST_ASSERT(avx2, "AVX-VNNI implies AVX2");
    } else {
        tests_run++;
        tests_passed++;
    }

    printf("\n=== Results: %d/%d passed", tests_passed, tests_run);
    if (tests_failed > 0)
        printf(", %d FAILED", tests_failed);
    printf(" ===\n");

    return tests_failed > 0 ? 1 : 0;
}
