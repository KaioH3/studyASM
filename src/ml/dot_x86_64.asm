; AVX2 dot product — x86_64 (NASM, System V ABI)
; int32_t dot_i8(const int8_t *a, const uint8_t *b, size_t len)
;   rdi = a (signed int8)
;   rsi = b (unsigned uint8)
;   rdx = len
;   returns sum of a[i]*b[i] in eax
;
; Uses vpmaddubsw + vpmaddwd (AVX2) to compute unsigned×signed dot product.
; vpmaddubsw: unsigned*signed bytes → signed words (pairwise)
; vpmaddwd:   signed words pairwise → dwords (with implied ×1 weights)
; Combined effect is equivalent to vpdpbusd (AVX-VNNI).
; Processes 32 bytes per iteration (ymm = 256 bits = 32 bytes).

section .rodata
align 32
ONES_W:
    dw 1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1

section .text
global dot_i8

dot_i8:
    vpxor       ymm0, ymm0, ymm0       ; zero accumulator
    vmovdqa     ymm3, [rel ONES_W]     ; word-of-ones for vpmaddwd

    cmp         rdx, 32
    jb          .tail_setup

.loop32:
    vmovdqu     ymm1, [rsi]            ; load 32 unsigned bytes from b
    vmovdqu     ymm2, [rdi]            ; load 32 signed bytes from a
    vpmaddubsw  ymm1, ymm1, ymm2       ; u8×s8 → s16 pairwise (16 words)
    vpmaddwd    ymm1, ymm1, ymm3       ; s16 pairwise add → s32 (8 dwords)
    vpaddd      ymm0, ymm0, ymm1       ; accumulate
    add         rdi, 32
    add         rsi, 32
    sub         rdx, 32
    cmp         rdx, 32
    jae         .loop32

.tail_setup:
    ; Horizontal sum of ymm0 (8 × int32 → single int32)
    vextracti128 xmm1, ymm0, 1         ; xmm1 = upper 128 bits
    vpaddd      xmm0, xmm0, xmm1       ; xmm0 = sum of upper and lower
    vpshufd     xmm1, xmm0, 0x0E       ; xmm1 = { xmm0[2], xmm0[3], ?, ? }
    vpaddd      xmm0, xmm0, xmm1
    vpshufd     xmm1, xmm0, 0x01       ; xmm1 = { xmm0[1], ?, ?, ? }
    vpaddd      xmm0, xmm0, xmm1
    vmovd       eax, xmm0              ; eax = horizontal sum

    ; Scalar cleanup for remaining elements (rdx < 32)
    test        rdx, rdx
    jz          .done

.scalar_loop:
    movsx       ecx, byte [rdi]        ; load signed byte from a
    movzx       r8d, byte [rsi]        ; load unsigned byte from b
    imul        ecx, r8d               ; signed × unsigned
    add         eax, ecx               ; accumulate
    inc         rdi
    inc         rsi
    dec         rdx
    jnz         .scalar_loop

.done:
    vzeroupper
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
