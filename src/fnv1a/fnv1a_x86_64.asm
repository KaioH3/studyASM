; FNV-1a 64-bit hash — x86_64 (NASM, System V ABI)
; uint64_t fnv1a_hash(const uint8_t *data, size_t len)
;   rdi = data pointer
;   rsi = length
;   returns hash in rax

section .text
global fnv1a_hash

; FNV-1a constants
%define FNV_OFFSET_BASIS 0xcbf29ce484222325
%define FNV_PRIME        0x00000100000001b3

fnv1a_hash:
    mov     rax, FNV_OFFSET_BASIS   ; hash = offset basis
    test    rsi, rsi                ; if len == 0
    jz      .done

    mov     rcx, FNV_PRIME          ; load prime into rcx

.loop:
    movzx   rdx, byte [rdi]        ; load byte
    xor     rax, rdx               ; hash ^= byte
    imul    rax, rcx               ; hash *= FNV prime
    inc     rdi                    ; data++
    dec     rsi                    ; len--
    jnz     .loop

.done:
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
