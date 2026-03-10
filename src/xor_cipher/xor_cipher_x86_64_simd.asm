; XOR cipher SIMD — x86_64 (NASM, SSE2)
; void xor_cipher_simd(uint8_t *data, size_t len, const uint8_t *key, size_t key_len)
;   rdi = data, rsi = len, rdx = key, rcx = key_len
;
; Expands key to 16 bytes, processes 16 bytes/iter with pxor.

section .text
global xor_cipher_simd

xor_cipher_simd:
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

    ; Build 16-byte expanded key on stack
    sub     rsp, 16
    xor     r8, r8              ; offset = 0
.fill_loop:
    cmp     r8, 16
    je      .key_done
    mov     rax, r8
    xor     edx, edx
    div     rbx                 ; rdx = r8 % key_len
    movzx   eax, byte [r14 + rdx]
    mov     byte [rsp + r8], al
    inc     r8
    jmp     .fill_loop

.key_done:
    movdqu  xmm0, [rsp]        ; load expanded key
    add     rsp, 16

    mov     rdi, r12
    mov     rsi, r13

    ; SIMD loop: 16 bytes at a time
    cmp     rsi, 16
    jb      .scalar_setup

.simd_loop:
    movdqu  xmm1, [rdi]
    pxor    xmm1, xmm0
    movdqu  [rdi], xmm1
    add     rdi, 16
    sub     rsi, 16
    cmp     rsi, 16
    jae     .simd_loop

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
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.done:
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
