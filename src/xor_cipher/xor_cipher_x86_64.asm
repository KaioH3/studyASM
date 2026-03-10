; XOR cipher — x86_64 (NASM, System V ABI)
; void xor_cipher(uint8_t *data, size_t len, const uint8_t *key, size_t key_len)
;   rdi = data
;   rsi = len
;   rdx = key
;   rcx = key_len

section .text
global xor_cipher

xor_cipher:
    test    rsi, rsi
    jz      .done
    test    rcx, rcx
    jz      .done

    xor     r8, r8                  ; key index = 0

.loop:
    movzx   eax, byte [rdx + r8]   ; key byte
    xor     byte [rdi], al         ; data[i] ^= key[key_idx]
    inc     rdi                    ; data++

    inc     r8                     ; key_idx++
    cmp     r8, rcx
    jne     .no_reset
    xor     r8, r8                 ; reset key index to 0
.no_reset:
    dec     rsi
    jnz     .loop

.done:
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
