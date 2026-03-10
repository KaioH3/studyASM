; ReLU activation (AVX2) — x86_64 (NASM)
; void relu_i8(int8_t *data, size_t len)
;   rdi = data (signed int8, in-place)
;   rsi = len
;
; max(0, x) for each signed byte using vpmaxsb with zero vector.
; Processes 32 bytes per iteration.

section .text
global relu_i8

relu_i8:
    vpxor       ymm0, ymm0, ymm0       ; zero vector

    cmp         rsi, 32
    jb          .tail

.loop32:
    vmovdqu     ymm1, [rdi]            ; load 32 signed bytes
    vpmaxsb     ymm1, ymm1, ymm0       ; max(x, 0) per byte
    vmovdqu     [rdi], ymm1            ; store result
    add         rdi, 32
    sub         rsi, 32
    cmp         rsi, 32
    jae         .loop32

.tail:
    test        rsi, rsi
    jz          .done

.scalar:
    movsx       eax, byte [rdi]        ; load signed byte
    test        eax, eax
    cmovs       eax, esi               ; if negative, use 0 (but esi might not be 0)
    ; simpler: just branch
    jns         .store
    xor         eax, eax
.store:
    mov         byte [rdi], al
    inc         rdi
    dec         rsi
    jnz         .scalar

.done:
    vzeroupper
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
