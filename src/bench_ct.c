#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <stdint.h>
#include <math.h>
#include "ct.h"

#define WARMUP_ITERS   100
#define BENCH_ITERS    10000
#define TIMING_RUNS    1000

static volatile uint64_t sink64;
#define USE_RESULT_64(x) (sink64 = (x))

static double time_ns(struct timespec *start, struct timespec *end) {
    return (end->tv_sec - start->tv_sec) * 1e9 +
           (end->tv_nsec - start->tv_nsec);
}

typedef struct {
    const char *name;
    double ns_per_iter;
} bench_result_t;

static void print_result(bench_result_t *r) {
    printf("  %-25s %10.1f ns/iter\n", r->name, r->ns_per_iter);
}

static void print_separator(void) {
    printf("  %-25s %10s\n",
           "-------------------------", "----------");
}

/* Timing variance test: measures timing for different match lengths */
static void timing_test(const char *label,
                         uint64_t (*cmp_fn)(const uint8_t *, const uint8_t *, size_t),
                         size_t len) {
    uint8_t secret[256];
    uint8_t guess[256];
    double times[256];
    struct timespec start, end;

    memset(secret, 0xAA, sizeof(secret));
    if (len > sizeof(secret)) len = sizeof(secret);

    printf("\n  %s timing variance (len=%zu):\n", label, len);
    printf("  Match bytes | Avg time (ns) | Delta from mean\n");
    printf("  ------------|---------------|----------------\n");

    double sum_all = 0;

    for (size_t match = 0; match <= len; match += (len >= 16 ? len / 8 : 1)) {
        /* Build guess that matches 'match' prefix bytes */
        memset(guess, 0xBB, len);
        if (match > 0)
            memcpy(guess, secret, match);

        /* Warmup */
        for (int i = 0; i < 100; i++)
            USE_RESULT_64(cmp_fn(secret, guess, len));

        /* Measure */
        double total = 0;
        for (int i = 0; i < TIMING_RUNS; i++) {
            clock_gettime(CLOCK_MONOTONIC, &start);
            USE_RESULT_64(cmp_fn(secret, guess, len));
            clock_gettime(CLOCK_MONOTONIC, &end);
            total += time_ns(&start, &end);
        }
        times[match] = total / TIMING_RUNS;
        sum_all += times[match];
    }

    /* Calculate mean and variance */
    size_t n_points = 0;
    for (size_t m = 0; m <= len; m += (len >= 16 ? len / 8 : 1))
        n_points++;

    double mean = sum_all / n_points;
    double max_delta = 0;

    for (size_t match = 0; match <= len; match += (len >= 16 ? len / 8 : 1)) {
        double delta = times[match] - mean;
        double pct = (mean > 0) ? fabs(delta) / mean * 100.0 : 0;
        if (pct > max_delta) max_delta = pct;
        printf("  %11zu | %13.1f | %+.1f ns (%.1f%%)\n",
               match, times[match], delta, pct);
    }

    printf("  Max variance: %.1f%%\n", max_delta);
    if (max_delta < 5.0)
        printf("  PASS: constant-time (variance < 5%%)\n");
    else
        printf("  WARNING: timing varies with data (%.1f%% > 5%%)\n", max_delta);
}

/* memcmp wrapper matching our ct_eq signature for comparison */
static uint64_t memcmp_wrapper(const uint8_t *a, const uint8_t *b, size_t len) {
    return memcmp(a, b, len) == 0 ? 1 : 0;
}

int main(void) {
    struct timespec start, end;
    bench_result_t r;

    printf("==========================================================\n");
    printf("  Constant-Time Primitives — Benchmark + Timing Analysis\n");
    printf("==========================================================\n\n");

    /* ===== Performance benchmarks ===== */
    printf("▸ ct_select_u64\n");
    print_separator();
    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(ct_select_u64(10, 20, i & 1));
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(ct_select_u64(10, 20, i & 1));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ct_select_u64";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    print_result(&r);
    printf("\n");

    printf("▸ ct_is_zero\n");
    print_separator();
    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(ct_is_zero(i));
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(ct_is_zero(i));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ct_is_zero";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    print_result(&r);
    printf("\n");

    printf("▸ ct_eq (256 bytes)\n");
    print_separator();
    uint8_t buf_a[256], buf_b[256];
    memset(buf_a, 0xAA, 256);
    memset(buf_b, 0xAA, 256);
    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(ct_eq(buf_a, buf_b, 256));
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(ct_eq(buf_a, buf_b, 256));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ct_eq (256B)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    print_result(&r);
    printf("\n");

    printf("▸ ct_is_negative\n");
    print_separator();
    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(ct_is_negative(i - WARMUP_ITERS/2));
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(ct_is_negative(i - BENCH_ITERS/2));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ct_is_negative";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    print_result(&r);
    printf("\n");

    printf("▸ ct_lookup (256 entries x 4 bytes)\n");
    print_separator();
    uint8_t table[256 * 4];
    uint8_t out[4];
    for (int i = 0; i < 256; i++) {
        table[i*4] = (uint8_t)i;
        table[i*4+1] = (uint8_t)(i^0xFF);
        table[i*4+2] = (uint8_t)(i*3);
        table[i*4+3] = (uint8_t)(i+0x80);
    }
    for (int i = 0; i < WARMUP_ITERS; i++)
        ct_lookup(out, table, i & 0xFF, 256, 4);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        ct_lookup(out, table, i & 0xFF, 256, 4);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ct_lookup (256x4B)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    print_result(&r);
    printf("\n");

    /* ===== Timing variance tests ===== */
    printf("==========================================================\n");
    printf("  Timing Variance Analysis — ct_eq vs memcmp\n");
    printf("==========================================================\n");

    timing_test("ct_eq", ct_eq, 32);
    timing_test("memcmp (VULNERABLE)", memcmp_wrapper, 32);

    printf("\n");
    return 0;
}
