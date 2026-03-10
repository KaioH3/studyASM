#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "toolkit.h"

/* Mini test framework */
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

#define TEST_ASSERT_EQ_U32(a, b, msg) do { \
    uint32_t _a = (a), _b = (b); \
    tests_run++; \
    if (_a == _b) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got 0x%x, expected 0x%x (line %d)\n", \
               msg, _a, _b, __LINE__); \
    } \
} while (0)

#define TEST_ASSERT_EQ_STR(a, b, msg) do { \
    tests_run++; \
    if (strcmp((a), (b)) == 0) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got \"%s\", expected \"%s\" (line %d)\n", \
               msg, (a), (b), __LINE__); \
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

#define TEST_ASSERT_EQ_SSIZE(a, b, msg) do { \
    ssize_t _a = (a), _b = (b); \
    tests_run++; \
    if (_a == _b) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s — got %zd, expected %zd (line %d)\n", \
               msg, _a, _b, __LINE__); \
    } \
} while (0)

/* ===== FNV-1a Tests ===== */
static void test_fnv1a(void) {
    printf("[fnv1a]\n");

    /* Empty string */
    TEST_ASSERT_EQ_U64(
        fnv1a_hash((const uint8_t *)"", 0),
        0xcbf29ce484222325ULL,
        "empty string"
    );

    /* "foobar" — known FNV-1a 64-bit value */
    TEST_ASSERT_EQ_U64(
        fnv1a_hash((const uint8_t *)"foobar", 6),
        0x85944171f73967e8ULL,
        "foobar"
    );

    /* Single byte */
    TEST_ASSERT_EQ_U64(
        fnv1a_hash((const uint8_t *)"a", 1),
        0xaf63dc4c8601ec8cULL,
        "single byte 'a'"
    );

    /* "Hello, World!" */
    TEST_ASSERT_EQ_U64(
        fnv1a_hash((const uint8_t *)"Hello, World!", 13),
        0x6ef05bd7cc857c54ULL,
        "Hello, World!"
    );
}

/* ===== XOR Cipher Tests ===== */
static void test_xor_cipher(void) {
    printf("[xor_cipher]\n");

    /* Round-trip test */
    uint8_t data[] = "Hello, World!";
    size_t len = strlen((char *)data);
    uint8_t key[] = "secret";
    size_t key_len = 6;
    uint8_t original[32];
    memcpy(original, data, len);

    xor_cipher(data, len, key, key_len);
    TEST_ASSERT(memcmp(data, original, len) != 0, "encrypt changes data");

    xor_cipher(data, len, key, key_len);
    TEST_ASSERT_EQ_MEM(data, original, len, "decrypt restores data");

    /* Single byte key */
    uint8_t data2[] = {0xAA, 0xBB, 0xCC};
    uint8_t key2[] = {0xFF};
    xor_cipher(data2, 3, key2, 1);
    uint8_t expected2[] = {0x55, 0x44, 0x33};
    TEST_ASSERT_EQ_MEM(data2, expected2, 3, "single byte key XOR");

    /* Empty data */
    uint8_t empty = 0;
    xor_cipher(&empty, 0, key, key_len);
    TEST_ASSERT(empty == 0, "empty data unchanged");
}

/* ===== Hex Tests ===== */
static void test_hex(void) {
    printf("[hex]\n");

    char hex_out[64];
    uint8_t bin_out[32];

    /* Encode "Hello" */
    size_t n = hex_encode((const uint8_t *)"Hello", 5, hex_out);
    hex_out[n] = '\0';
    TEST_ASSERT_EQ_STR(hex_out, "48656c6c6f", "encode Hello");
    TEST_ASSERT_EQ_SSIZE(n, 10, "encode Hello length");

    /* Decode back */
    ssize_t dn = hex_decode("48656c6c6f", 10, bin_out);
    TEST_ASSERT_EQ_SSIZE(dn, 5, "decode Hello length");
    TEST_ASSERT_EQ_MEM(bin_out, "Hello", 5, "decode Hello content");

    /* Encode empty */
    n = hex_encode((const uint8_t *)"", 0, hex_out);
    TEST_ASSERT_EQ_SSIZE(n, 0, "encode empty");

    /* Decode uppercase */
    dn = hex_decode("48656C6C6F", 10, bin_out);
    TEST_ASSERT_EQ_SSIZE(dn, 5, "decode uppercase");
    TEST_ASSERT_EQ_MEM(bin_out, "Hello", 5, "decode uppercase content");

    /* Decode odd length → error */
    dn = hex_decode("ABC", 3, bin_out);
    TEST_ASSERT_EQ_SSIZE(dn, -1, "odd length returns -1");

    /* Decode invalid char → error */
    dn = hex_decode("ZZZZ", 4, bin_out);
    TEST_ASSERT_EQ_SSIZE(dn, -1, "invalid char returns -1");
}

/* ===== Base64 Tests ===== */
static void test_base64(void) {
    printf("[base64]\n");

    char b64_out[128];
    uint8_t bin_out[128];

    /* RFC 4648 test vectors */
    struct { const char *plain; const char *encoded; } vectors[] = {
        {"",       ""},
        {"f",      "Zg=="},
        {"fo",     "Zm8="},
        {"foo",    "Zm9v"},
        {"foob",   "Zm9vYg=="},
        {"fooba",  "Zm9vYmE="},
        {"foobar", "Zm9vYmFy"},
    };

    for (size_t i = 0; i < sizeof(vectors) / sizeof(vectors[0]); i++) {
        size_t plen = strlen(vectors[i].plain);
        size_t n = base64_encode((const uint8_t *)vectors[i].plain, plen, b64_out);
        b64_out[n] = '\0';
        TEST_ASSERT_EQ_STR(b64_out, vectors[i].encoded, vectors[i].plain);

        if (n > 0) {
            ssize_t dn = base64_decode(vectors[i].encoded, strlen(vectors[i].encoded), bin_out);
            TEST_ASSERT_EQ_SSIZE(dn, (ssize_t)plen, "decode length");
            TEST_ASSERT_EQ_MEM(bin_out, vectors[i].plain, plen, "decode content");
        }
    }

    /* Invalid base64 */
    ssize_t dn = base64_decode("!!!!", 4, bin_out);
    TEST_ASSERT_EQ_SSIZE(dn, -1, "invalid base64 returns -1");
}

/* ===== CRC-32 Tests ===== */
static void test_crc32(void) {
    printf("[crc32]\n");

    /* Canonical check value: CRC-32 of "123456789" = 0xCBF43926 */
    TEST_ASSERT_EQ_U32(
        crc32_hash((const uint8_t *)"123456789", 9),
        0xCBF43926,
        "123456789"
    );

    /* Empty → 0x00000000 */
    TEST_ASSERT_EQ_U32(
        crc32_hash((const uint8_t *)"", 0),
        0x00000000,
        "empty string"
    );

    /* Single byte */
    TEST_ASSERT_EQ_U32(
        crc32_hash((const uint8_t *)"a", 1),
        0xE8B7BE43,
        "single byte 'a'"
    );
}

/* ===== Main ===== */
int main(void) {
    printf("=== Assembly Crypto Toolkit Tests ===\n\n");

    test_fnv1a();
    test_xor_cipher();
    test_hex();
    test_base64();
    test_crc32();

    printf("\n=== Results: %d/%d passed", tests_passed, tests_run);
    if (tests_failed > 0)
        printf(", %d FAILED", tests_failed);
    printf(" ===\n");

    return tests_failed > 0 ? 1 : 0;
}
