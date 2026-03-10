// SHA-256 single-block transform — AArch64 (GAS, ARMv8 Crypto Extension)
// void sha256_block(uint8_t *state, const uint8_t *data)
//   x0 = state (32 bytes, 8 × uint32_t: H0..H7)
//   x1 = data  (64 bytes, one message block, big-endian per SHA-256 spec)
//
// Uses ARMv8 SHA-256 instructions: sha256h, sha256h2, sha256su0, sha256su1

    .section .rodata
    .align 4

// SHA-256 round constants K[0..63]
.LK256:
    .word 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5
    .word 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
    .word 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3
    .word 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
    .word 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc
    .word 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
    .word 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7
    .word 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
    .word 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13
    .word 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
    .word 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3
    .word 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
    .word 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5
    .word 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
    .word 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208
    .word 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2

    .text
    .global sha256_block
    .type   sha256_block, %function

sha256_block:
    // Save callee-saved SIMD registers
    stp     d8, d9, [sp, #-64]!
    stp     d10, d11, [sp, #16]
    stp     d12, d13, [sp, #32]
    stp     d14, d15, [sp, #48]

    // Load current state: ABCD and EFGH
    ld1     {v8.4s, v9.4s}, [x0]   // v8 = ABCD, v9 = EFGH

    // Save original state for final addition
    mov     v10.16b, v8.16b         // ABCD_SAVE
    mov     v11.16b, v9.16b         // EFGH_SAVE

    // Load message block (big-endian) and byte-swap to host order
    ld1     {v0.16b, v1.16b, v2.16b, v3.16b}, [x1]
    rev32   v0.16b, v0.16b          // W[0..3]
    rev32   v1.16b, v1.16b          // W[4..7]
    rev32   v2.16b, v2.16b          // W[8..11]
    rev32   v3.16b, v3.16b          // W[12..15]

    // Load K constants base address
    adr     x2, .LK256

    // Rounds 0-3
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v0.4s     // W + K
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    mov     v10.16b, v8.16b         // save for sha256h2 next round

    // Rounds 4-7
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v1.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v0.4s, v1.4s
    mov     v10.16b, v8.16b

    // Rounds 8-11
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v2.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v1.4s, v2.4s
    sha256su1   v0.4s, v2.4s, v3.4s
    mov     v10.16b, v8.16b

    // Rounds 12-15
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v3.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v2.4s, v3.4s
    sha256su1   v1.4s, v3.4s, v0.4s
    mov     v10.16b, v8.16b

    // Macro-like pattern for rounds 16-63 (message schedule + hash)
    // Round group: sha256su0(Wn, Wn+1), sha256su1(Wn-2, Wn+1, Wn+2), hash

    // Rounds 16-19 (W0 updated)
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v0.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v3.4s, v0.4s
    sha256su1   v2.4s, v0.4s, v1.4s
    mov     v10.16b, v8.16b

    // Rounds 20-23
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v1.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v0.4s, v1.4s
    sha256su1   v3.4s, v1.4s, v2.4s
    mov     v10.16b, v8.16b

    // Rounds 24-27
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v2.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v1.4s, v2.4s
    sha256su1   v0.4s, v2.4s, v3.4s
    mov     v10.16b, v8.16b

    // Rounds 28-31
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v3.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v2.4s, v3.4s
    sha256su1   v1.4s, v3.4s, v0.4s
    mov     v10.16b, v8.16b

    // Rounds 32-35
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v0.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v3.4s, v0.4s
    sha256su1   v2.4s, v0.4s, v1.4s
    mov     v10.16b, v8.16b

    // Rounds 36-39
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v1.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v0.4s, v1.4s
    sha256su1   v3.4s, v1.4s, v2.4s
    mov     v10.16b, v8.16b

    // Rounds 40-43
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v2.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v1.4s, v2.4s
    sha256su1   v0.4s, v2.4s, v3.4s
    mov     v10.16b, v8.16b

    // Rounds 44-47
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v3.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v2.4s, v3.4s
    sha256su1   v1.4s, v3.4s, v0.4s
    mov     v10.16b, v8.16b

    // Rounds 48-51
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v0.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su0   v3.4s, v0.4s
    sha256su1   v2.4s, v0.4s, v1.4s
    mov     v10.16b, v8.16b

    // Rounds 52-55
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v1.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    sha256su1   v3.4s, v1.4s, v2.4s
    mov     v10.16b, v8.16b

    // Rounds 56-59
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v2.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s
    mov     v10.16b, v8.16b

    // Rounds 60-63
    ld1     {v4.4s}, [x2], #16
    add     v4.4s, v4.4s, v3.4s
    sha256h     q8, q9, v4.4s
    sha256h2    q9, q10, v4.4s

    // Add original state back
    // Reload saved state from stack-saved copies
    // v10/v11 were overwritten; use ldp from [x0] again
    ld1     {v10.4s, v11.4s}, [x0]
    add     v8.4s, v8.4s, v10.4s    // ABCD + orig ABCD
    add     v9.4s, v9.4s, v11.4s    // EFGH + orig EFGH

    // Store updated state
    st1     {v8.4s, v9.4s}, [x0]

    // Restore callee-saved SIMD registers
    ldp     d14, d15, [sp, #48]
    ldp     d12, d13, [sp, #32]
    ldp     d10, d11, [sp, #16]
    ldp     d8, d9, [sp], #64
    ret

    .size   sha256_block, . - sha256_block
