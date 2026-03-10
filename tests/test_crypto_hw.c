#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "crypto_hw.h"

static int tests_run = 0;
static int tests_passed = 0;
static int tests_failed = 0;

#define TEST_ASSERT_EQ_MEM(a, b, n, msg) do { \
    tests_run++; \
    if (memcmp((a), (b), (n)) == 0) { \
        tests_passed++; \
    } else { \
        tests_failed++; \
        printf("  FAIL: %s (line %d)\n    got:      ", msg, __LINE__); \
        for (size_t _i = 0; _i < (size_t)(n); _i++) printf("%02x", ((uint8_t*)(a))[_i]); \
        printf("\n    expected: "); \
        for (size_t _i = 0; _i < (size_t)(n); _i++) printf("%02x", ((uint8_t*)(b))[_i]); \
        printf("\n"); \
    } \
} while (0)

static void hex_to_bytes(const char *hex, uint8_t *out, size_t out_len) {
    for (size_t i = 0; i < out_len; i++) {
        unsigned int byte;
        sscanf(hex + i * 2, "%2x", &byte);
        out[i] = (uint8_t)byte;
    }
}

/* ===== AES-128 Tests (NIST FIPS 197 Appendix B) ===== */
static void test_aes(void) {
    printf("[aes-128]\n");

    /* NIST FIPS 197 Appendix B test vector */
    uint8_t key[16], plaintext[16], expected_ct[16];
    hex_to_bytes("2b7e151628aed2a6abf7158809cf4f3c", key, 16);
    hex_to_bytes("3243f6a8885a308d313198a2e0370734", plaintext, 16);
    hex_to_bytes("3925841d02dc09fbdc118597196a0b32", expected_ct, 16);

    /* Key expansion */
    uint8_t round_keys[176] __attribute__((aligned(16)));
    aes_expand_key(key, round_keys);

    /* Verify first round key is the original key */
    TEST_ASSERT_EQ_MEM(round_keys, key, 16, "round_key[0] == original key");

    /* Encrypt */
    uint8_t ciphertext[16];
    aes_encrypt_block(plaintext, ciphertext, round_keys);
    TEST_ASSERT_EQ_MEM(ciphertext, expected_ct, 16, "AES-128 encrypt (FIPS 197 App B)");

    /* Decrypt */
    uint8_t decrypted[16];
    aes_decrypt_block(ciphertext, decrypted, round_keys);
    TEST_ASSERT_EQ_MEM(decrypted, plaintext, 16, "AES-128 decrypt round-trip");

    /* NIST SP 800-38A test vector (ECB, AES-128) */
    uint8_t key2[16], pt2[16], ct2[16];
    hex_to_bytes("2b7e151628aed2a6abf7158809cf4f3c", key2, 16);
    hex_to_bytes("6bc1bee22e409f96e93d7e117393172a", pt2, 16);
    hex_to_bytes("3ad77bb40d7a3660a89ecaf32466ef97", ct2, 16);

    uint8_t rk2[176] __attribute__((aligned(16)));
    aes_expand_key(key2, rk2);

    uint8_t result[16];
    aes_encrypt_block(pt2, result, rk2);
    TEST_ASSERT_EQ_MEM(result, ct2, 16, "AES-128 encrypt (SP 800-38A block 1)");

    aes_decrypt_block(result, decrypted, rk2);
    TEST_ASSERT_EQ_MEM(decrypted, pt2, 16, "AES-128 decrypt (SP 800-38A block 1)");

    /* Additional test: encrypt then decrypt returns original */
    uint8_t test_data[16] = {0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77,
                              0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff};
    uint8_t test_key[16] = {0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
                             0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f};
    uint8_t rk3[176] __attribute__((aligned(16)));
    aes_expand_key(test_key, rk3);
    aes_encrypt_block(test_data, ciphertext, rk3);
    aes_decrypt_block(ciphertext, decrypted, rk3);
    TEST_ASSERT_EQ_MEM(decrypted, test_data, 16, "AES-128 encrypt/decrypt round-trip (all bytes)");
}

/* ===== SHA-256 Tests (NIST FIPS 180-4) ===== */
static void test_sha256(void) {
    printf("[sha256]\n");

    /* SHA-256 initial state (H0-H7) */
    uint32_t init_state[8] = {
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    };

    /* Test 1: SHA-256("abc") — single block with padding */
    /* "abc" = 0x61,0x62,0x63 followed by padding:
       0x80, then zeros, then length in bits (24 = 0x18) as big-endian 64-bit */
    uint8_t block_abc[64];
    memset(block_abc, 0, 64);
    block_abc[0] = 0x61; /* 'a' */
    block_abc[1] = 0x62; /* 'b' */
    block_abc[2] = 0x63; /* 'c' */
    block_abc[3] = 0x80; /* padding bit */
    /* Length in bits = 24 = 0x18, stored as big-endian 64-bit at offset 56 */
    block_abc[63] = 0x18;

    uint32_t state[8];
    memcpy(state, init_state, 32);
    sha256_block((uint8_t *)state, block_abc);

    /* Expected: ba7816bf 8f01cfea 414140de 5dae2223 b00361a3 96177a9c b410ff61 f20015ad */
    uint32_t expected_abc[8] = {
        0xba7816bf, 0x8f01cfea, 0x414140de, 0x5dae2223,
        0xb00361a3, 0x96177a9c, 0xb410ff61, 0xf20015ad
    };
    TEST_ASSERT_EQ_MEM(state, expected_abc, 32, "SHA-256(\"abc\")");

    /* Test 2: SHA-256("") — empty string, single block (just padding) */
    uint8_t block_empty[64];
    memset(block_empty, 0, 64);
    block_empty[0] = 0x80; /* padding bit, length = 0 */

    memcpy(state, init_state, 32);
    sha256_block((uint8_t *)state, block_empty);

    /* Expected: e3b0c442 98fc1c14 9afbf4c8 996fb924 27ae41e4 649b934c a495991b 7852b855 */
    uint32_t expected_empty[8] = {
        0xe3b0c442, 0x98fc1c14, 0x9afbf4c8, 0x996fb924,
        0x27ae41e4, 0x649b934c, 0xa495991b, 0x7852b855
    };
    TEST_ASSERT_EQ_MEM(state, expected_empty, 32, "SHA-256(\"\")");
}

int main(void) {
    printf("=== Hardware Crypto Tests ===\n\n");

    test_aes();
    test_sha256();

    printf("\n=== Results: %d/%d passed", tests_passed, tests_run);
    if (tests_failed > 0)
        printf(", %d FAILED", tests_failed);
    printf(" ===\n");

    return tests_failed > 0 ? 1 : 0;
}
