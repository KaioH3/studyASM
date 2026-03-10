; XOR cipher AVX2 — x86_64 (NASM, AVX2)
; void xor_cipher_avx2(uint8_t *data, size_t len, const uint8_t *key, size_t key_len)
;   rdi = data, rsi = len, rdx = key, rcx = key_len
;
; Same as SSE2 version but processes 32 bytes per iteration using ymm registers.
; vpxor ymm instead of pxor xmm.

section .text
global xor_cipher_avx2

xor_cipher_avx2:
    test    rsi, rsi
    jz      .done
    test    rcx, rcx
    jz      .done

    push    rbx
    push    r12
    push    r13
    push    r14

    mov     r12, rdi            ; data
    mov     r13, rsi            ; len
    mov     r14, rdx            ; key
    mov     rbx, rcx            ; key_len

    ; Build 32-byte expanded key on stack (key[i % key_len] for i=0..31)
    sub     rsp, 32
    xor     r8, r8              ; offset = 0
.fill_loop:
    cmp     r8, 32
    je      .key_done
    mov     rax, r8
    xor     edx, edx
    div     rbx                 ; rdx = r8 % key_len
    movzx   eax, byte [r14 + rdx]
    mov     byte [rsp + r8], al
    inc     r8
    jmp     .fill_loop

.key_done:
    vmovdqu ymm0, [rsp]        ; load 32-byte expanded key
    add     rsp, 32

    mov     rdi, r12
    mov     rsi, r13

    ; AVX2 loop: 32 bytes at a time
    cmp     rsi, 32
    jb      .scalar_setup

.avx2_loop:
    vmovdqu ymm1, [rdi]        ; load 32 bytes of data
    vpxor   ymm1, ymm1, ymm0  ; XOR with expanded key
    vmovdqu [rdi], ymm1        ; store result
    add     rdi, 32
    sub     rsi, 32
    cmp     rsi, 32
    jae     .avx2_loop

.scalar_setup:
    test    rsi, rsi
    jz      .epilog

    ; key_offset = bytes_processed % key_len
    mov     rcx, r13
    sub     rcx, rsi            ; bytes_processed
    mov     rax, rcx
    xor     edx, edx
    div     rbx
    mov     r8, rdx             ; key index

.scalar_loop:
    movzx   eax, byte [r14 + r8]
    xor     byte [rdi], al
    inc     rdi
    inc     r8
    cmp     r8, rbx
    jne     .no_reset
    xor     r8, r8
.no_reset:
    dec     rsi
    jnz     .scalar_loop

.epilog:
    vzeroupper                  ; avoid AVX-SSE transition penalty
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.done:
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
