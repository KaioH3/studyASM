; AES-128 using AES-NI hardware instructions
;   aes_expand_key(key, round_keys)  — expand 16B key to 176B
;   aes_encrypt_block(in, out, rk)   — encrypt 16B block
;   aes_decrypt_block(in, out, rk)   — decrypt 16B block

section .text

; ─── Key expansion helper ───
; Input:  xmm1 = current round key, xmm2 = aeskeygenassist output
; Output: xmm1 = next round key
key_expand_assist:
    pshufd  xmm2, xmm2, 0xFF       ; broadcast dword 3 (with RCON result)
    movdqa  xmm3, xmm1
    pslldq  xmm3, 4
    pxor    xmm1, xmm3
    movdqa  xmm3, xmm1
    pslldq  xmm3, 4
    pxor    xmm1, xmm3
    movdqa  xmm3, xmm1
    pslldq  xmm3, 4
    pxor    xmm1, xmm3
    pxor    xmm1, xmm2
    ret

; ─── aes_expand_key(key, round_keys) ───
;   rdi = 16-byte input key
;   rsi = output buffer for 11 round keys (176 bytes, 16-byte aligned preferred)
global aes_expand_key
aes_expand_key:
    movdqu  xmm1, [rdi]
    movdqa  [rsi], xmm1             ; rk[0]

    aeskeygenassist xmm2, xmm1, 0x01
    call    key_expand_assist
    movdqa  [rsi + 16], xmm1        ; rk[1]

    aeskeygenassist xmm2, xmm1, 0x02
    call    key_expand_assist
    movdqa  [rsi + 32], xmm1        ; rk[2]

    aeskeygenassist xmm2, xmm1, 0x04
    call    key_expand_assist
    movdqa  [rsi + 48], xmm1        ; rk[3]

    aeskeygenassist xmm2, xmm1, 0x08
    call    key_expand_assist
    movdqa  [rsi + 64], xmm1        ; rk[4]

    aeskeygenassist xmm2, xmm1, 0x10
    call    key_expand_assist
    movdqa  [rsi + 80], xmm1        ; rk[5]

    aeskeygenassist xmm2, xmm1, 0x20
    call    key_expand_assist
    movdqa  [rsi + 96], xmm1        ; rk[6]

    aeskeygenassist xmm2, xmm1, 0x40
    call    key_expand_assist
    movdqa  [rsi + 112], xmm1       ; rk[7]

    aeskeygenassist xmm2, xmm1, 0x80
    call    key_expand_assist
    movdqa  [rsi + 128], xmm1       ; rk[8]

    aeskeygenassist xmm2, xmm1, 0x1b
    call    key_expand_assist
    movdqa  [rsi + 144], xmm1       ; rk[9]

    aeskeygenassist xmm2, xmm1, 0x36
    call    key_expand_assist
    movdqa  [rsi + 160], xmm1       ; rk[10]

    ret

; ─── aes_encrypt_block(in, out, round_keys) ───
;   rdi = 16-byte plaintext
;   rsi = 16-byte output
;   rdx = 176-byte expanded round keys
global aes_encrypt_block
aes_encrypt_block:
    movdqu  xmm0, [rdi]             ; load plaintext
    pxor    xmm0, [rdx]             ; initial round key whitening

    aesenc  xmm0, [rdx + 16]        ; round 1
    aesenc  xmm0, [rdx + 32]        ; round 2
    aesenc  xmm0, [rdx + 48]        ; round 3
    aesenc  xmm0, [rdx + 64]        ; round 4
    aesenc  xmm0, [rdx + 80]        ; round 5
    aesenc  xmm0, [rdx + 96]        ; round 6
    aesenc  xmm0, [rdx + 112]       ; round 7
    aesenc  xmm0, [rdx + 128]       ; round 8
    aesenc  xmm0, [rdx + 144]       ; round 9
    aesenclast xmm0, [rdx + 160]    ; round 10 (final)

    movdqu  [rsi], xmm0             ; store ciphertext
    ret

; ─── aes_decrypt_block(in, out, round_keys) ───
;   rdi = 16-byte ciphertext
;   rsi = 16-byte output
;   rdx = 176-byte expanded round keys (forward schedule)
;   Note: rounds 9-1 need aesimc to convert forward keys to inverse
global aes_decrypt_block
aes_decrypt_block:
    movdqu  xmm0, [rdi]             ; load ciphertext
    pxor    xmm0, [rdx + 160]       ; XOR with last round key (rk[10])

    ; Rounds 9 through 1: apply aesimc then aesdec
    movdqa  xmm1, [rdx + 144]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 9

    movdqa  xmm1, [rdx + 128]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 8

    movdqa  xmm1, [rdx + 112]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 7

    movdqa  xmm1, [rdx + 96]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 6

    movdqa  xmm1, [rdx + 80]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 5

    movdqa  xmm1, [rdx + 64]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 4

    movdqa  xmm1, [rdx + 48]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 3

    movdqa  xmm1, [rdx + 32]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 2

    movdqa  xmm1, [rdx + 16]
    aesimc  xmm1, xmm1
    aesdec  xmm0, xmm1              ; round 1

    aesdeclast xmm0, [rdx]          ; round 0 (no aesimc, uses rk[0] directly)

    movdqu  [rsi], xmm0             ; store plaintext
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
