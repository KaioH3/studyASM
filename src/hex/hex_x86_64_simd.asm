; Hex encode SIMD — x86_64 (NASM, SSSE3)
; size_t hex_encode_simd(const uint8_t *data, size_t len, char *out)
;   rdi = data, rsi = len, rdx = out
;   returns output length in rax
;
; Uses pshufb for parallel nibble-to-hex lookup, processing 16 bytes → 32 hex chars.

section .rodata
align 16
; Hex digit lookup table for pshufb (indices 0-15 → '0'-'9','a'-'f')
hex_lut:
    db '0','1','2','3','4','5','6','7'
    db '8','9','a','b','c','d','e','f'

; Mask for isolating low nibble
align 16
low_nibble_mask:
    db 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    db 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F

section .text
global hex_encode_simd

hex_encode_simd:
    push    rbx
    mov     rcx, rdx            ; rcx = out pointer
    xor     eax, eax            ; output count = 0

    ; Load constants
    movdqa  xmm2, [rel hex_lut]
    movdqa  xmm3, [rel low_nibble_mask]

    ; Process 16 bytes at a time
    cmp     rsi, 16
    jb      .scalar

.simd_loop:
    movdqu  xmm0, [rdi]        ; load 16 input bytes

    ; Split into high and low nibbles
    movdqa  xmm1, xmm0
    psrlw   xmm1, 4            ; shift right by 4 (per word, but we mask)
    pand    xmm1, xmm3         ; high nibbles (masked to 4 bits)
    pand    xmm0, xmm3         ; low nibbles

    ; Lookup hex chars via pshufb
    movdqa  xmm4, xmm2
    pshufb  xmm4, xmm1         ; hex chars for high nibbles
    movdqa  xmm5, xmm2
    pshufb  xmm5, xmm0         ; hex chars for low nibbles

    ; Interleave: high[0],low[0],high[1],low[1],...
    movdqa  xmm0, xmm4
    punpcklbw xmm0, xmm5       ; interleave low 8 bytes
    movdqa  xmm1, xmm4
    punpckhbw xmm1, xmm5       ; interleave high 8 bytes

    ; Store 32 hex chars
    movdqu  [rcx], xmm0        ; first 16 chars
    movdqu  [rcx + 16], xmm1   ; next 16 chars

    add     rdi, 16
    add     rcx, 32
    add     rax, 32
    sub     rsi, 16
    cmp     rsi, 16
    jae     .simd_loop

.scalar:
    ; Handle remaining bytes with scalar code
    test    rsi, rsi
    jz      .done

    lea     rbx, [rel hex_lut]

.scalar_loop:
    movzx   edx, byte [rdi]
    mov     r8d, edx
    shr     r8d, 4
    and     edx, 0x0f
    movzx   r8d, byte [rbx + r8]
    mov     byte [rcx], r8b
    movzx   edx, byte [rbx + rdx]
    mov     byte [rcx + 1], dl
    add     rcx, 2
    add     rax, 2
    inc     rdi
    dec     rsi
    jnz     .scalar_loop

.done:
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
