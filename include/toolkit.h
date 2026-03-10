#ifndef TOOLKIT_H
#define TOOLKIT_H

#include <stdint.h>
#include <stddef.h>
#include <sys/types.h>

/* FNV-1a 64-bit hash */
uint64_t fnv1a_hash(const uint8_t *data, size_t len);

/* XOR cipher — encrypts/decrypts in-place */
void xor_cipher(uint8_t *data, size_t len, const uint8_t *key, size_t key_len);

/* Hex encode: writes 2*len chars to out, returns output length */
size_t hex_encode(const uint8_t *data, size_t len, char *out);

/* Hex decode: returns bytes written, -1 on invalid input */
ssize_t hex_decode(const char *hex, size_t len, uint8_t *out);

/* Base64 encode (RFC 4648): returns output length */
size_t base64_encode(const uint8_t *data, size_t len, char *out);

/* Base64 decode: returns bytes written, -1 on invalid input */
ssize_t base64_decode(const char *b64, size_t len, uint8_t *out);

/* CRC-32 (IEEE 802.3) */
uint32_t crc32_hash(const uint8_t *data, size_t len);

/* SIMD-optimized variants (x86_64: SSE2/SSSE3/SSE4.2, AArch64: NEON/CRC) */
void xor_cipher_simd(uint8_t *data, size_t len, const uint8_t *key, size_t key_len);
size_t hex_encode_simd(const uint8_t *data, size_t len, char *out);
uint32_t crc32_hash_simd(const uint8_t *data, size_t len);

/* AVX2-optimized variants (x86_64 only) */
void xor_cipher_avx2(uint8_t *data, size_t len, const uint8_t *key, size_t key_len);
size_t hex_encode_avx2(const uint8_t *data, size_t len, char *out);

#endif
