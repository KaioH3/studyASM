#ifndef CRYPTO_HW_H
#define CRYPTO_HW_H

#include <stdint.h>
#include <stddef.h>

/* AES-128 key expansion: expands 16-byte key into 11 round keys (176 bytes) */
void aes_expand_key(const uint8_t *key, uint8_t *round_keys);

/* AES-128 single block encrypt (16 bytes) using expanded round keys */
void aes_encrypt_block(const uint8_t *in, uint8_t *out, const uint8_t *round_keys);

/* AES-128 single block decrypt (16 bytes) using expanded round keys */
void aes_decrypt_block(const uint8_t *in, uint8_t *out, const uint8_t *round_keys);

/* SHA-256 hash of a single 64-byte block, updating 32-byte state */
void sha256_block(uint8_t *state, const uint8_t *data);

#endif
