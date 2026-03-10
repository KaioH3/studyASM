#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <stdint.h>
#include "toolkit.h"

#define WARMUP_ITERS   100
#define BENCH_ITERS    10000
#define DATA_SIZE      4096

/* Prevent compiler from optimizing away benchmark results */
static volatile uint64_t sink64;
static volatile uint32_t sink32;
#define USE_RESULT_64(x) (sink64 = (x))
#define USE_RESULT_32(x) (sink32 = (x))

static double time_ns(struct timespec *start, struct timespec *end) {
    return (end->tv_sec - start->tv_sec) * 1e9 +
           (end->tv_nsec - start->tv_nsec);
}

typedef struct {
    const char *name;
    double ns_per_iter;
    double mb_per_sec;
} bench_result_t;

static void print_result(bench_result_t *r) {
    printf("  %-20s %10.1f ns/iter  %8.1f MB/s\n",
           r->name, r->ns_per_iter, r->mb_per_sec);
}

static void print_separator(void) {
    printf("  %-20s %10s           %8s\n",
           "--------------------", "----------", "--------");
}

/* Reference C implementations for comparison */
static uint64_t fnv1a_c(const uint8_t *data, size_t len) {
    uint64_t hash = 0xcbf29ce484222325ULL;
    for (size_t i = 0; i < len; i++) {
        hash ^= data[i];
        hash *= 0x00000100000001b3ULL;
    }
    return hash;
}

static void xor_cipher_c(uint8_t *data, size_t len,
                          const uint8_t *key, size_t key_len) {
    for (size_t i = 0; i < len; i++)
        data[i] ^= key[i % key_len];
}

static uint32_t crc32_c(const uint8_t *data, size_t len) {
    static uint32_t table[256];
    static int init = 0;
    if (!init) {
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int j = 0; j < 8; j++)
                c = (c & 1) ? (c >> 1) ^ 0xEDB88320 : c >> 1;
            table[i] = c;
        }
        init = 1;
    }
    uint32_t crc = 0xFFFFFFFF;
    for (size_t i = 0; i < len; i++)
        crc = table[(crc ^ data[i]) & 0xFF] ^ (crc >> 8);
    return crc ^ 0xFFFFFFFF;
}

static const char b64_chars[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static size_t base64_encode_c(const uint8_t *data, size_t len, char *out) {
    size_t oi = 0;
    size_t i;
    for (i = 0; i + 2 < len; i += 3) {
        uint32_t v = (data[i] << 16) | (data[i+1] << 8) | data[i+2];
        out[oi++] = b64_chars[(v >> 18) & 0x3F];
        out[oi++] = b64_chars[(v >> 12) & 0x3F];
        out[oi++] = b64_chars[(v >>  6) & 0x3F];
        out[oi++] = b64_chars[v & 0x3F];
    }
    if (i < len) {
        uint32_t v = data[i] << 16;
        if (i + 1 < len) v |= data[i+1] << 8;
        out[oi++] = b64_chars[(v >> 18) & 0x3F];
        out[oi++] = b64_chars[(v >> 12) & 0x3F];
        out[oi++] = (i + 1 < len) ? b64_chars[(v >> 6) & 0x3F] : '=';
        out[oi++] = '=';
    }
    return oi;
}

static size_t hex_encode_c(const uint8_t *data, size_t len, char *out) {
    static const char hex[] = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        out[i*2]     = hex[data[i] >> 4];
        out[i*2 + 1] = hex[data[i] & 0x0F];
    }
    return len * 2;
}

int main(void) {
    /* Generate test data */
    uint8_t *data = malloc(DATA_SIZE);
    uint8_t *scratch = malloc(DATA_SIZE);
    char *out_buf = malloc(DATA_SIZE * 4);
    srand(42);
    for (int i = 0; i < DATA_SIZE; i++)
        data[i] = rand() & 0xFF;

    uint8_t key[] = "benchmark_key_16";
    size_t key_len = 16;

    struct timespec start, end;
    bench_result_t r;

    printf("╔══════════════════════════════════════════════════════╗\n");
    printf("║     Assembly Crypto Toolkit — Benchmark Suite       ║\n");
    printf("║     Data size: %d bytes, %d iterations%s║\n",
           DATA_SIZE, BENCH_ITERS, "           ");
    printf("╚══════════════════════════════════════════════════════╝\n\n");

    /* ===== FNV-1a ===== */
    printf("▸ FNV-1a Hash\n");
    print_separator();

    /* Warmup */
    for (int i = 0; i < WARMUP_ITERS; i++)
        fnv1a_hash(data, DATA_SIZE);

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(fnv1a_hash(data, DATA_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(fnv1a_c(data, DATA_SIZE));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(fnv1a_c(data, DATA_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== XOR Cipher ===== */
    printf("▸ XOR Cipher\n");
    print_separator();

    memcpy(scratch, data, DATA_SIZE);
    for (int i = 0; i < WARMUP_ITERS; i++)
        xor_cipher(scratch, DATA_SIZE, key, key_len);

    memcpy(scratch, data, DATA_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        xor_cipher(scratch, DATA_SIZE, key, key_len);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (scalar)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    memcpy(scratch, data, DATA_SIZE);
    for (int i = 0; i < WARMUP_ITERS; i++)
        xor_cipher_simd(scratch, DATA_SIZE, key, key_len);

    memcpy(scratch, data, DATA_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        xor_cipher_simd(scratch, DATA_SIZE, key, key_len);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (SIMD)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

#if defined(__x86_64__) || defined(_M_X64)
    memcpy(scratch, data, DATA_SIZE);
    for (int i = 0; i < WARMUP_ITERS; i++)
        xor_cipher_avx2(scratch, DATA_SIZE, key, key_len);

    memcpy(scratch, data, DATA_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        xor_cipher_avx2(scratch, DATA_SIZE, key, key_len);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (AVX2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
#endif

    memcpy(scratch, data, DATA_SIZE);
    for (int i = 0; i < WARMUP_ITERS; i++)
        xor_cipher_c(scratch, DATA_SIZE, key, key_len);

    memcpy(scratch, data, DATA_SIZE);
    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        xor_cipher_c(scratch, DATA_SIZE, key, key_len);
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== Hex Encode ===== */
    printf("▸ Hex Encode\n");
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(hex_encode(data, DATA_SIZE, out_buf));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(hex_encode(data, DATA_SIZE, out_buf));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (scalar)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(hex_encode_simd(data, DATA_SIZE, out_buf));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(hex_encode_simd(data, DATA_SIZE, out_buf));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (SIMD)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

#if defined(__x86_64__) || defined(_M_X64)
    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(hex_encode_avx2(data, DATA_SIZE, out_buf));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(hex_encode_avx2(data, DATA_SIZE, out_buf));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (AVX2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
#endif

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(hex_encode_c(data, DATA_SIZE, out_buf));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(hex_encode_c(data, DATA_SIZE, out_buf));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== Base64 Encode ===== */
    printf("▸ Base64 Encode\n");
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(base64_encode(data, DATA_SIZE, out_buf));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(base64_encode(data, DATA_SIZE, out_buf));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_64(base64_encode_c(data, DATA_SIZE, out_buf));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_64(base64_encode_c(data, DATA_SIZE, out_buf));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    /* ===== CRC-32 ===== */
    printf("▸ CRC-32\n");
    print_separator();

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_32(crc32_hash(data, DATA_SIZE));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_32(crc32_hash(data, DATA_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (scalar)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_32(crc32_hash_simd(data, DATA_SIZE));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_32(crc32_hash_simd(data, DATA_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "ASM (SIMD/HW)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);

    for (int i = 0; i < WARMUP_ITERS; i++)
        USE_RESULT_32(crc32_c(data, DATA_SIZE));

    clock_gettime(CLOCK_MONOTONIC, &start);
    for (int i = 0; i < BENCH_ITERS; i++)
        USE_RESULT_32(crc32_c(data, DATA_SIZE));
    clock_gettime(CLOCK_MONOTONIC, &end);
    r.name = "C (gcc -O2)";
    r.ns_per_iter = time_ns(&start, &end) / BENCH_ITERS;
    r.mb_per_sec = (double)DATA_SIZE / r.ns_per_iter * 1000.0;
    print_result(&r);
    printf("\n");

    free(data);
    free(scratch);
    free(out_buf);
    return 0;
}
