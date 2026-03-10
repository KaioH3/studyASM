/*
 * demo.c — Demonstration of the Assembly Crypto Toolkit
 *
 * This program shows how to call the assembly-implemented functions
 * from C code. The same binary produces identical results whether
 * running on x86_64, AArch64, or RISC-V 64 — the only difference
 * is which assembly implementation gets linked.
 *
 * Build:  make              (native)
 *         make ARCH=aarch64  (cross-compile for ARM64)
 *         make ARCH=rv64     (cross-compile for RISC-V)
 *
 * Run:    ./build/<arch>/demo
 */

#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "toolkit.h"

static void print_hex_bytes(const uint8_t *data, size_t len) {
    for (size_t i = 0; i < len; i++)
        printf("%02x", data[i]);
}

int main(void) {
    printf("========================================\n");
    printf("  Assembly Crypto Toolkit — Demo\n");
    printf("  Same code, 3 architectures, 1 result\n");
    printf("========================================\n\n");

    /* --- FNV-1a Hash --- */
    const char *msg = "Hello, World!";
    uint64_t hash = fnv1a_hash((const uint8_t *)msg, strlen(msg));
    printf("[FNV-1a]\n");
    printf("  Input:  \"%s\"\n", msg);
    printf("  Hash:   0x%016lx\n\n", hash);

    /* --- CRC-32 --- */
    const char *check = "123456789";
    uint32_t crc = crc32_hash((const uint8_t *)check, strlen(check));
    printf("[CRC-32]\n");
    printf("  Input:    \"%s\"\n", check);
    printf("  Checksum: 0x%08x\n", crc);
    printf("  Expected: 0xcbf43926 %s\n\n",
           crc == 0xCBF43926 ? "(MATCH)" : "(MISMATCH!)");

    /* --- Hex Encode/Decode Round-Trip --- */
    const char *text = "Assembly rocks!";
    size_t text_len = strlen(text);
    char hex_buf[128];
    uint8_t decoded[128];

    size_t hex_len = hex_encode((const uint8_t *)text, text_len, hex_buf);
    hex_buf[hex_len] = '\0';
    ssize_t dec_len = hex_decode(hex_buf, hex_len, decoded);

    printf("[Hex Encode/Decode]\n");
    printf("  Input:   \"%s\"\n", text);
    printf("  Encoded: %s\n", hex_buf);
    printf("  Decoded: \"%.*s\" %s\n\n",
           (int)dec_len, decoded,
           (dec_len == (ssize_t)text_len && memcmp(decoded, text, text_len) == 0)
               ? "(ROUND-TRIP OK)" : "(MISMATCH!)");

    /* --- Base64 Encode/Decode Round-Trip --- */
    const char *data = "RISC-V is an open ISA!";
    size_t data_len = strlen(data);
    char b64_buf[128];
    uint8_t b64_decoded[128];

    size_t b64_len = base64_encode((const uint8_t *)data, data_len, b64_buf);
    b64_buf[b64_len] = '\0';
    ssize_t b64_dec_len = base64_decode(b64_buf, b64_len, b64_decoded);

    printf("[Base64 Encode/Decode]\n");
    printf("  Input:   \"%s\"\n", data);
    printf("  Encoded: %s\n", b64_buf);
    printf("  Decoded: \"%.*s\" %s\n\n",
           (int)b64_dec_len, b64_decoded,
           (b64_dec_len == (ssize_t)data_len && memcmp(b64_decoded, data, data_len) == 0)
               ? "(ROUND-TRIP OK)" : "(MISMATCH!)");

    /* --- XOR Cipher Round-Trip --- */
    const char *secret = "top secret data!";
    const char *key = "mykey";
    size_t secret_len = strlen(secret);
    size_t key_len = strlen(key);
    uint8_t cipher_buf[128];
    uint8_t plain_buf[128];

    memcpy(cipher_buf, secret, secret_len);
    xor_cipher(cipher_buf, secret_len, (const uint8_t *)key, key_len);

    printf("[XOR Cipher]\n");
    printf("  Input:     \"%s\"\n", secret);
    printf("  Key:       \"%s\"\n", key);
    printf("  Encrypted: ");
    print_hex_bytes(cipher_buf, secret_len);
    printf("\n");

    memcpy(plain_buf, cipher_buf, secret_len);
    xor_cipher(plain_buf, secret_len, (const uint8_t *)key, key_len);

    printf("  Decrypted: \"%.*s\" %s\n\n",
           (int)secret_len, plain_buf,
           memcmp(plain_buf, secret, secret_len) == 0
               ? "(ROUND-TRIP OK)" : "(MISMATCH!)");

    printf("========================================\n");
    printf("  All operations completed successfully\n");
    printf("========================================\n");

    return 0;
}
