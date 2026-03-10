# SHA-256 single-block transform — RISC-V 64 (GAS, software)
# void sha256_block(uint8_t *state, const uint8_t *data)
#   a0 = state (32 bytes, 8 × uint32_t: H0..H7)
#   a1 = data  (64 bytes, one message block, big-endian per SHA-256 spec)
#
# Pure scalar implementation: message schedule on stack, 64-round compression loop.
# All intermediate values masked to 32-bit via slli/srli.

    .section .rodata
    .align 8

.LK256_rv:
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
    .type   sha256_block, @function

# Helper macros aren't available in GAS easily, so we use a loop-based approach.
# Stack layout: W[0..63] = 256 bytes + saved registers

sha256_block:
    # Save callee-saved registers
    # Stack: 256 (W array) + 13*8 (s0-s11 + ra) = 360, round to 368
    addi    sp, sp, -368
    sd      ra, 360(sp)
    sd      s0, 352(sp)
    sd      s1, 344(sp)
    sd      s2, 336(sp)
    sd      s3, 328(sp)
    sd      s4, 320(sp)
    sd      s5, 312(sp)
    sd      s6, 304(sp)
    sd      s7, 296(sp)
    sd      s8, 288(sp)
    sd      s9, 280(sp)
    sd      s10, 272(sp)
    sd      s11, 264(sp)

    mv      s0, a0              # state pointer
    mv      s1, a1              # data pointer

    # W array is at sp+0..sp+255 (64 × 4 bytes)

    # Step 1: Load message schedule W[0..15] from data (big-endian → host)
    li      t0, 0               # i = 0
.Lload_w:
    slli    t1, t0, 2           # byte offset = i * 4
    add     t2, s1, t1          # &data[i*4]

    # Big-endian load: byte-swap 4 bytes
    lbu     t3, 0(t2)           # MSB
    lbu     t4, 1(t2)
    lbu     t5, 2(t2)
    lbu     t6, 3(t2)           # LSB
    slli    t3, t3, 24
    slli    t4, t4, 16
    slli    t5, t5, 8
    or      t3, t3, t4
    or      t3, t3, t5
    or      t3, t3, t6          # t3 = W[i] as 32-bit value

    # Store to stack W array
    add     t2, sp, t1
    sw      t3, 0(t2)

    addi    t0, t0, 1
    li      t1, 16
    blt     t0, t1, .Lload_w

    # Step 2: Expand message schedule W[16..63]
    # W[i] = sigma1(W[i-2]) + W[i-7] + sigma0(W[i-15]) + W[i-16]
    # sigma0(x) = ROTR(7,x) ^ ROTR(18,x) ^ SHR(3,x)
    # sigma1(x) = ROTR(17,x) ^ ROTR(19,x) ^ SHR(10,x)
    li      t0, 16              # i = 16

.Lexpand_w:
    # Load W[i-2]
    addi    t1, t0, -2
    slli    t1, t1, 2
    add     t1, sp, t1
    lwu     t2, 0(t1)          # W[i-2] (unsigned for bit ops)

    # sigma1(W[i-2]) = ROTR(17,x) ^ ROTR(18,x) ^ SHR(10,x) -- WAIT
    # Correction: sigma1(x) = ROTR(17,x) ^ ROTR(19,x) ^ SHR(10,x)

    # ROTR(n, x) for 32-bit: (x >> n) | (x << (32-n)), masked to 32 bits
    # ROTR(17, t2)
    srli    t3, t2, 17
    slli    t4, t2, 15          # 32-17=15
    or      t3, t3, t4
    slli    t3, t3, 32
    srli    t3, t3, 32          # mask to 32 bits

    # ROTR(19, t2)
    srli    t4, t2, 19
    slli    t5, t2, 13          # 32-19=13
    or      t4, t4, t5
    slli    t4, t4, 32
    srli    t4, t4, 32

    # SHR(10, t2)
    srli    t5, t2, 10
    slli    t5, t5, 32
    srli    t5, t5, 32

    xor     t3, t3, t4
    xor     t3, t3, t5          # t3 = sigma1(W[i-2])

    # Load W[i-7]
    addi    t1, t0, -7
    slli    t1, t1, 2
    add     t1, sp, t1
    lwu     t4, 0(t1)

    add     t3, t3, t4          # + W[i-7]

    # Load W[i-15]
    addi    t1, t0, -15
    slli    t1, t1, 2
    add     t1, sp, t1
    lwu     t2, 0(t1)

    # sigma0(W[i-15]) = ROTR(7,x) ^ ROTR(18,x) ^ SHR(3,x)
    srli    t4, t2, 7
    slli    t5, t2, 25
    or      t4, t4, t5
    slli    t4, t4, 32
    srli    t4, t4, 32

    srli    t5, t2, 18
    slli    t6, t2, 14
    or      t5, t5, t6
    slli    t5, t5, 32
    srli    t5, t5, 32

    srli    t6, t2, 3
    slli    t6, t6, 32
    srli    t6, t6, 32

    xor     t4, t4, t5
    xor     t4, t4, t6          # t4 = sigma0(W[i-15])

    add     t3, t3, t4          # + sigma0(W[i-15])

    # Load W[i-16]
    addi    t1, t0, -16
    slli    t1, t1, 2
    add     t1, sp, t1
    lwu     t4, 0(t1)

    add     t3, t3, t4          # + W[i-16]

    # Mask to 32 bits
    slli    t3, t3, 32
    srli    t3, t3, 32

    # Store W[i]
    slli    t1, t0, 2
    add     t1, sp, t1
    sw      t3, 0(t1)

    addi    t0, t0, 1
    li      t1, 64
    blt     t0, t1, .Lexpand_w

    # Step 3: Load state variables a..h
    # s2=a, s3=b, s4=c, s5=d, s6=e, s7=f, s8=g, s10=h
    lwu     s2, 0(s0)           # a = H0
    lwu     s3, 4(s0)           # b = H1
    lwu     s4, 8(s0)           # c = H2
    lwu     s5, 12(s0)          # d = H3
    lwu     s6, 16(s0)          # e = H4
    lwu     s7, 20(s0)          # f = H5
    lwu     s8, 24(s0)          # g = H6
    lwu     s10, 28(s0)         # h = H7

    # Load K constants base
    la      s11, .LK256_rv

    # Step 4: 64 rounds of compression
    li      s9, 0               # round counter

.Lround:
    # Sigma1(e) = ROTR(6,e) ^ ROTR(11,e) ^ ROTR(25,e)
    srli    t0, s6, 6
    slli    t1, s6, 26
    or      t0, t0, t1
    slli    t0, t0, 32
    srli    t0, t0, 32

    srli    t1, s6, 11
    slli    t2, s6, 21
    or      t1, t1, t2
    slli    t1, t1, 32
    srli    t1, t1, 32

    srli    t2, s6, 25
    slli    t3, s6, 7
    or      t2, t2, t3
    slli    t2, t2, 32
    srli    t2, t2, 32

    xor     t0, t0, t1
    xor     t0, t0, t2          # t0 = Sigma1(e)

    # Ch(e,f,g) = (e & f) ^ (~e & g)
    and     t1, s6, s7
    not     t2, s6
    and     t2, t2, s8
    xor     t1, t1, t2          # t1 = Ch(e,f,g)
    slli    t1, t1, 32
    srli    t1, t1, 32

    # T1 = h + Sigma1(e) + Ch(e,f,g) + K[i] + W[i]
    add     t3, s10, t0         # h + Sigma1
    add     t3, t3, t1          # + Ch
    slli    t4, s9, 2
    add     t4, s11, t4
    lwu     t5, 0(t4)           # K[i]
    add     t3, t3, t5
    add     t4, sp, t4
    sub     t4, t4, s11         # offset into W
    add     t4, sp, t4
    # Actually: load W[i] from stack
    slli    t4, s9, 2
    add     t4, sp, t4
    lwu     t5, 0(t4)           # W[i]
    add     t3, t3, t5
    slli    t3, t3, 32
    srli    t3, t3, 32          # T1 (32-bit)

    # Sigma0(a) = ROTR(2,a) ^ ROTR(13,a) ^ ROTR(22,a)
    srli    t0, s2, 2
    slli    t1, s2, 30
    or      t0, t0, t1
    slli    t0, t0, 32
    srli    t0, t0, 32

    srli    t1, s2, 13
    slli    t2, s2, 19
    or      t1, t1, t2
    slli    t1, t1, 32
    srli    t1, t1, 32

    srli    t2, s2, 22
    slli    t4, s2, 10
    or      t2, t2, t4
    slli    t2, t2, 32
    srli    t2, t2, 32

    xor     t0, t0, t1
    xor     t0, t0, t2          # t0 = Sigma0(a)

    # Maj(a,b,c) = (a & b) ^ (a & c) ^ (b & c)
    and     t1, s2, s3
    and     t2, s2, s4
    and     t4, s3, s4
    xor     t1, t1, t2
    xor     t1, t1, t4          # t1 = Maj(a,b,c)
    slli    t1, t1, 32
    srli    t1, t1, 32

    # T2 = Sigma0(a) + Maj(a,b,c)
    add     t0, t0, t1
    slli    t0, t0, 32
    srli    t0, t0, 32          # T2

    # Update working variables
    mv      s10, s8             # h = g
    mv      s8, s7              # g = f
    mv      s7, s6              # f = e
    add     s6, s5, t3          # e = d + T1
    slli    s6, s6, 32
    srli    s6, s6, 32
    mv      s5, s4              # d = c
    mv      s4, s3              # c = b
    mv      s3, s2              # b = a
    add     s2, t3, t0          # a = T1 + T2
    slli    s2, s2, 32
    srli    s2, s2, 32

    addi    s9, s9, 1
    li      t0, 64
    blt     s9, t0, .Lround

    # Step 5: Add compressed state to original state
    lwu     t0, 0(s0)
    add     s2, s2, t0
    slli    s2, s2, 32
    srli    s2, s2, 32
    sw      s2, 0(s0)

    lwu     t0, 4(s0)
    add     s3, s3, t0
    slli    s3, s3, 32
    srli    s3, s3, 32
    sw      s3, 4(s0)

    lwu     t0, 8(s0)
    add     s4, s4, t0
    slli    s4, s4, 32
    srli    s4, s4, 32
    sw      s4, 8(s0)

    lwu     t0, 12(s0)
    add     s5, s5, t0
    slli    s5, s5, 32
    srli    s5, s5, 32
    sw      s5, 12(s0)

    lwu     t0, 16(s0)
    add     s6, s6, t0
    slli    s6, s6, 32
    srli    s6, s6, 32
    sw      s6, 16(s0)

    lwu     t0, 20(s0)
    add     s7, s7, t0
    slli    s7, s7, 32
    srli    s7, s7, 32
    sw      s7, 20(s0)

    lwu     t0, 24(s0)
    add     s8, s8, t0
    slli    s8, s8, 32
    srli    s8, s8, 32
    sw      s8, 24(s0)

    lwu     t0, 28(s0)
    add     s10, s10, t0
    slli    s10, s10, 32
    srli    s10, s10, 32
    sw      s10, 28(s0)

    # Restore callee-saved registers
    ld      s11, 264(sp)
    ld      s10, 272(sp)
    ld      s9, 280(sp)
    ld      s8, 288(sp)
    ld      s7, 296(sp)
    ld      s6, 304(sp)
    ld      s5, 312(sp)
    ld      s4, 320(sp)
    ld      s3, 328(sp)
    ld      s2, 336(sp)
    ld      s1, 344(sp)
    ld      s0, 352(sp)
    ld      ra, 360(sp)
    addi    sp, sp, 368
    ret

    .size   sha256_block, . - sha256_block
