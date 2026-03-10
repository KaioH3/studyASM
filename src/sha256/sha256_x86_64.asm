; SHA-256 single-block transform — x86_64 (NASM, SHA-NI)
; void sha256_block(uint8_t *state, const uint8_t *data)
;   rdi = state (32 bytes, 8 x uint32_t: H0..H7)
;   rsi = data  (64 bytes, one message block)
;
; Direct translation of Linux kernel sha256_ni_asm.S (Intel/Sean Gulley)
; to NASM Intel syntax for single-block processing.

section .rodata
align 16

SHUF_MASK:
    db 3,2,1,0, 7,6,5,4, 11,10,9,8, 15,14,13,12

align 16
K256:
    dd 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5
    dd 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
    dd 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3
    dd 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
    dd 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc
    dd 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
    dd 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7
    dd 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
    dd 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13
    dd 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
    dd 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3
    dd 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
    dd 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5
    dd 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
    dd 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208
    dd 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2

section .text
global sha256_block

; Register allocation (matches Linux kernel sha256_ni_asm.S):
;   xmm0  = MSG       (implicit operand for sha256rnds2)
;   xmm1  = STATE0    (ABEF)
;   xmm2  = STATE1    (CDGH)
;   xmm3  = MSGTMP0
;   xmm4  = MSGTMP1
;   xmm5  = MSGTMP2
;   xmm6  = MSGTMP3
;   xmm7  = MSGTMP4   (scratch for palignr)
;   xmm8  = SHUF_MASK
;   xmm9  = ABEF_SAVE
;   xmm10 = CDGH_SAVE

sha256_block:
    movdqa  xmm8, [rel SHUF_MASK]
    lea     rax, [rel K256]

    ; Load state: DCBA,HGFE → ABEF,CDGH
    movdqu  xmm1, [rdi]            ; STATE0 = H0,H1,H2,H3
    movdqu  xmm2, [rdi + 16]       ; STATE1 = H4,H5,H6,H7

    pshufd  xmm1, xmm1, 0xB1       ; CDAB
    pshufd  xmm2, xmm2, 0x1B       ; EFGH
    movdqa  xmm7, xmm1             ; save CDAB
    palignr xmm1, xmm2, 8          ; STATE0 = ABEF
    pblendw xmm2, xmm7, 0xF0       ; STATE1 = CDGH

    ; Save state for final addition
    movdqa  xmm9, xmm1             ; ABEF_SAVE
    movdqa  xmm10, xmm2            ; CDGH_SAVE

    ; ---- Rounds 0-3 ----
    movdqu  xmm0, [rsi]
    pshufb  xmm0, xmm8
    movdqa  xmm3, xmm0             ; MSGTMP0 = W[0..3]
    paddd   xmm0, [rax]
    sha256rnds2 xmm2, xmm1         ; STATE1 updated (low 2 rounds)
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2         ; STATE0 updated (high 2 rounds)

    ; ---- Rounds 4-7 ----
    movdqu  xmm0, [rsi + 16]
    pshufb  xmm0, xmm8
    movdqa  xmm4, xmm0             ; MSGTMP1 = W[4..7]
    paddd   xmm0, [rax + 16]
    sha256rnds2 xmm2, xmm1
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm3, xmm4          ; start schedule for MSGTMP0

    ; ---- Rounds 8-11 ----
    movdqu  xmm0, [rsi + 32]
    pshufb  xmm0, xmm8
    movdqa  xmm5, xmm0             ; MSGTMP2 = W[8..11]
    paddd   xmm0, [rax + 32]
    sha256rnds2 xmm2, xmm1
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm4, xmm5          ; start schedule for MSGTMP1

    ; ---- Rounds 12-15 ----
    movdqu  xmm0, [rsi + 48]
    pshufb  xmm0, xmm8
    movdqa  xmm6, xmm0             ; MSGTMP3 = W[12..15]
    paddd   xmm0, [rax + 48]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm6
    palignr xmm7, xmm5, 4
    paddd   xmm3, xmm7
    sha256msg2 xmm3, xmm6
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm5, xmm6

    ; ---- Rounds 16-19 ----
    movdqa  xmm0, xmm3
    paddd   xmm0, [rax + 64]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm3
    palignr xmm7, xmm6, 4
    paddd   xmm4, xmm7
    sha256msg2 xmm4, xmm3
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm6, xmm3

    ; ---- Rounds 20-23 ----
    movdqa  xmm0, xmm4
    paddd   xmm0, [rax + 80]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm4
    palignr xmm7, xmm3, 4
    paddd   xmm5, xmm7
    sha256msg2 xmm5, xmm4
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm3, xmm4

    ; ---- Rounds 24-27 ----
    movdqa  xmm0, xmm5
    paddd   xmm0, [rax + 96]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm5
    palignr xmm7, xmm4, 4
    paddd   xmm6, xmm7
    sha256msg2 xmm6, xmm5
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm4, xmm5

    ; ---- Rounds 28-31 ----
    movdqa  xmm0, xmm6
    paddd   xmm0, [rax + 112]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm6
    palignr xmm7, xmm5, 4
    paddd   xmm3, xmm7
    sha256msg2 xmm3, xmm6
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm5, xmm6

    ; ---- Rounds 32-35 ----
    movdqa  xmm0, xmm3
    paddd   xmm0, [rax + 128]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm3
    palignr xmm7, xmm6, 4
    paddd   xmm4, xmm7
    sha256msg2 xmm4, xmm3
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm6, xmm3

    ; ---- Rounds 36-39 ----
    movdqa  xmm0, xmm4
    paddd   xmm0, [rax + 144]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm4
    palignr xmm7, xmm3, 4
    paddd   xmm5, xmm7
    sha256msg2 xmm5, xmm4
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm3, xmm4

    ; ---- Rounds 40-43 ----
    movdqa  xmm0, xmm5
    paddd   xmm0, [rax + 160]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm5
    palignr xmm7, xmm4, 4
    paddd   xmm6, xmm7
    sha256msg2 xmm6, xmm5
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm4, xmm5

    ; ---- Rounds 44-47 ----
    movdqa  xmm0, xmm6
    paddd   xmm0, [rax + 176]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm6
    palignr xmm7, xmm5, 4
    paddd   xmm3, xmm7
    sha256msg2 xmm3, xmm6
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm5, xmm6

    ; ---- Rounds 48-51 ----
    movdqa  xmm0, xmm3
    paddd   xmm0, [rax + 192]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm3
    palignr xmm7, xmm6, 4
    paddd   xmm4, xmm7
    sha256msg2 xmm4, xmm3
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2
    sha256msg1 xmm6, xmm3

    ; ---- Rounds 52-55 ----
    movdqa  xmm0, xmm4
    paddd   xmm0, [rax + 208]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm4
    palignr xmm7, xmm3, 4
    paddd   xmm5, xmm7
    sha256msg2 xmm5, xmm4
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2

    ; ---- Rounds 56-59 ----
    movdqa  xmm0, xmm5
    paddd   xmm0, [rax + 224]
    sha256rnds2 xmm2, xmm1
    movdqa  xmm7, xmm5
    palignr xmm7, xmm4, 4
    paddd   xmm6, xmm7
    sha256msg2 xmm6, xmm5
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2

    ; ---- Rounds 60-63 ----
    movdqa  xmm0, xmm6
    paddd   xmm0, [rax + 240]
    sha256rnds2 xmm2, xmm1
    pshufd  xmm0, xmm0, 0x0E
    sha256rnds2 xmm1, xmm2

    ; Add saved state
    paddd   xmm1, xmm9             ; STATE0 += ABEF_SAVE
    paddd   xmm2, xmm10            ; STATE1 += CDGH_SAVE

    ; Convert back: ABEF,CDGH → DCBA,HGFE
    pshufd  xmm1, xmm1, 0x1B       ; FEBA
    pshufd  xmm2, xmm2, 0xB1       ; DCHG
    movdqa  xmm7, xmm1             ; save FEBA
    pblendw xmm1, xmm2, 0xF0       ; DCBA
    palignr xmm2, xmm7, 8          ; HGFE

    movdqu  [rdi],      xmm1
    movdqu  [rdi + 16], xmm2

    ret

section .note.GNU-stack noalloc noexec nowrite progbits
