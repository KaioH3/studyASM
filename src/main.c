#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "toolkit.h"
#include "ct.h"
#include "crypto_hw.h"
#include "cpudetect.h"
#include "ml.h"

static void print_hex(const uint8_t *data, size_t len) {
    for (size_t i = 0; i < len; i++)
        printf("%02x", data[i]);
}

static int hex_char_to_nibble(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int hex_string_to_bytes(const char *hex, uint8_t *out, size_t out_len) {
    size_t hex_len = strlen(hex);
    if (hex_len != out_len * 2) return -1;
    for (size_t i = 0; i < out_len; i++) {
        int hi = hex_char_to_nibble(hex[i*2]);
        int lo = hex_char_to_nibble(hex[i*2 + 1]);
        if (hi < 0 || lo < 0) return -1;
        out[i] = (uint8_t)((hi << 4) | lo);
    }
    return 0;
}

static void usage(const char *prog) {
    fprintf(stderr,
        "Usage: %s <command> [args...]\n"
        "\n"
        "Commands:\n"
        "  fnv1a <string>                 FNV-1a hash of string\n"
        "  xor <string> <key>             XOR cipher encrypt\n"
        "  hex-encode <string>            Hex encode\n"
        "  hex-decode <hex>               Hex decode\n"
        "  base64-encode <string>         Base64 encode\n"
        "  base64-decode <b64>            Base64 decode\n"
        "  crc32 <string>                 CRC-32 checksum\n"
        "  ct-select <a> <b> <flag>       Constant-time select\n"
        "  ct-is-zero <value>             Constant-time zero test\n"
        "  ct-eq <str1> <str2>            Constant-time string equality\n"
        "  ct-is-negative <value>         Constant-time sign test\n"
        "  cpu-info                       Show CPU feature detection\n"
        "  aes-encrypt <hex_pt> <hex_key> AES-128 encrypt block\n"
        "  aes-decrypt <hex_ct> <hex_key> AES-128 decrypt block\n"
        "  sha256 <string>                SHA-256 hash of string\n",
        prog);
}

int main(int argc, char *argv[]) {
    if (argc < 2) {
        usage(argv[0]);
        return 1;
    }

    const char *cmd = argv[1];

    /* Commands that don't need input arg */
    if (strcmp(cmd, "cpu-info") == 0) {
        cpu_print_features();
        return 0;
    }

    if (argc < 3) {
        usage(argv[0]);
        return 1;
    }

    const char *input = argv[2];
    size_t input_len = strlen(input);

    if (strcmp(cmd, "fnv1a") == 0) {
        uint64_t h = fnv1a_hash((const uint8_t *)input, input_len);
        printf("0x%016lx\n", h);

    } else if (strcmp(cmd, "xor") == 0) {
        if (argc < 4) { usage(argv[0]); return 1; }
        const char *key = argv[3];
        size_t key_len = strlen(key);
        uint8_t *buf = malloc(input_len);
        memcpy(buf, input, input_len);
        xor_cipher(buf, input_len, (const uint8_t *)key, key_len);
        print_hex(buf, input_len);
        printf("\n");
        free(buf);

    } else if (strcmp(cmd, "hex-encode") == 0) {
        char *out = malloc(input_len * 2 + 1);
        size_t n = hex_encode((const uint8_t *)input, input_len, out);
        out[n] = '\0';
        printf("%s\n", out);
        free(out);

    } else if (strcmp(cmd, "hex-decode") == 0) {
        uint8_t *out = malloc(input_len / 2 + 1);
        ssize_t n = hex_decode(input, input_len, out);
        if (n < 0) {
            fprintf(stderr, "Invalid hex input\n");
            free(out);
            return 1;
        }
        fwrite(out, 1, n, stdout);
        printf("\n");
        free(out);

    } else if (strcmp(cmd, "base64-encode") == 0) {
        char *out = malloc((input_len + 2) / 3 * 4 + 1);
        size_t n = base64_encode((const uint8_t *)input, input_len, out);
        out[n] = '\0';
        printf("%s\n", out);
        free(out);

    } else if (strcmp(cmd, "base64-decode") == 0) {
        uint8_t *out = malloc(input_len * 3 / 4 + 1);
        ssize_t n = base64_decode(input, input_len, out);
        if (n < 0) {
            fprintf(stderr, "Invalid base64 input\n");
            free(out);
            return 1;
        }
        fwrite(out, 1, n, stdout);
        printf("\n");
        free(out);

    } else if (strcmp(cmd, "crc32") == 0) {
        uint32_t c = crc32_hash((const uint8_t *)input, input_len);
        printf("0x%08x\n", c);

    } else if (strcmp(cmd, "ct-select") == 0) {
        if (argc < 5) { usage(argv[0]); return 1; }
        uint64_t a = strtoull(input, NULL, 0);
        uint64_t b = strtoull(argv[3], NULL, 0);
        uint64_t flag = strtoull(argv[4], NULL, 0);
        printf("%lu\n", (unsigned long)ct_select_u64(a, b, flag));

    } else if (strcmp(cmd, "ct-is-zero") == 0) {
        uint64_t val = strtoull(input, NULL, 0);
        printf("%lu\n", (unsigned long)ct_is_zero(val));

    } else if (strcmp(cmd, "ct-eq") == 0) {
        if (argc < 4) { usage(argv[0]); return 1; }
        const char *s2 = argv[3];
        size_t cmp_len = input_len < strlen(s2) ? input_len : strlen(s2);
        if (input_len != strlen(s2)) {
            printf("0\n");
        } else {
            printf("%lu\n", (unsigned long)ct_eq(
                (const uint8_t *)input, (const uint8_t *)s2, cmp_len));
        }

    } else if (strcmp(cmd, "ct-is-negative") == 0) {
        int64_t val = strtoll(input, NULL, 0);
        printf("%lu\n", (unsigned long)ct_is_negative(val));

    } else if (strcmp(cmd, "aes-encrypt") == 0) {
        if (argc < 4) { usage(argv[0]); return 1; }
        uint8_t plaintext[16], key[16];
        if (hex_string_to_bytes(input, plaintext, 16) != 0) {
            fprintf(stderr, "Invalid plaintext hex (need 32 hex chars)\n");
            return 1;
        }
        if (hex_string_to_bytes(argv[3], key, 16) != 0) {
            fprintf(stderr, "Invalid key hex (need 32 hex chars)\n");
            return 1;
        }
        uint8_t round_keys[176] __attribute__((aligned(16)));
        aes_expand_key(key, round_keys);
        uint8_t ciphertext[16];
        aes_encrypt_block(plaintext, ciphertext, round_keys);
        print_hex(ciphertext, 16);
        printf("\n");

    } else if (strcmp(cmd, "aes-decrypt") == 0) {
        if (argc < 4) { usage(argv[0]); return 1; }
        uint8_t ciphertext[16], key[16];
        if (hex_string_to_bytes(input, ciphertext, 16) != 0) {
            fprintf(stderr, "Invalid ciphertext hex (need 32 hex chars)\n");
            return 1;
        }
        if (hex_string_to_bytes(argv[3], key, 16) != 0) {
            fprintf(stderr, "Invalid key hex (need 32 hex chars)\n");
            return 1;
        }
        uint8_t round_keys[176] __attribute__((aligned(16)));
        aes_expand_key(key, round_keys);
        uint8_t plaintext[16];
        aes_decrypt_block(ciphertext, plaintext, round_keys);
        print_hex(plaintext, 16);
        printf("\n");

    } else if (strcmp(cmd, "sha256") == 0) {
        /* SHA-256 initial state */
        uint32_t state[8] = {
            0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
            0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
        };

        /* Pad message into 64-byte block(s) */
        /* For simplicity, handle single-block messages (up to 55 bytes) */
        if (input_len > 55) {
            fprintf(stderr, "Input too long (max 55 bytes for single-block SHA-256)\n");
            return 1;
        }

        uint8_t block[64];
        memset(block, 0, 64);
        memcpy(block, input, input_len);
        block[input_len] = 0x80;
        /* Length in bits as big-endian 64-bit at offset 56 */
        uint64_t bit_len = (uint64_t)input_len * 8;
        for (int i = 7; i >= 0; i--) {
            block[56 + (7 - i)] = (uint8_t)(bit_len >> (i * 8));
        }

        sha256_block((uint8_t *)state, block);

        /* Print hash as big-endian hex */
        for (int i = 0; i < 8; i++)
            printf("%08x", state[i]);
        printf("\n");

    } else {
        fprintf(stderr, "Unknown command: %s\n", cmd);
        usage(argv[0]);
        return 1;
    }

    return 0;
}
