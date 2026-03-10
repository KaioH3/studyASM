; Hex encode AVX2 — x86_64 (NASM)
; size_t hex_encode_avx2(const uint8_t *data, size_t len, char *out)
;   rdi = data, rsi = len, rdx = out
;   returns output length in rax
;
; Uses vpshufb for parallel nibble-to-hex lookup, processing 32 bytes → 64 hex chars.
; Based on the SSSE3 version but widened to 256-bit ymm registers.

section .rodata
align 16
; Hex digit lookup table (16 bytes, broadcast to both ymm lanes)
hex_lut_avx2:
    db '0','1','2','3','4','5','6','7'
    db '8','9','a','b','c','d','e','f'

align 16
low_nibble_mask_avx2:
    db 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    db 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F

section .text
global hex_encode_avx2

hex_encode_avx2:
    push    rbx
    mov     rcx, rdx            ; rcx = out pointer
    xor     eax, eax            ; output count = 0

    ; Broadcast 16-byte LUT to both ymm lanes
    vmovdqa     xmm2, [rel hex_lut_avx2]
    vinserti128 ymm2, ymm2, xmm2, 1    ; ymm2 = LUT in both lanes

    vmovdqa     xmm3, [rel low_nibble_mask_avx2]
    vinserti128 ymm3, ymm3, xmm3, 1    ; ymm3 = 0x0F mask in both lanes

    cmp     rsi, 32
    jb      .scalar

.avx2_loop:
    vmovdqu ymm0, [rdi]            ; load 32 input bytes

    ; Split into high and low nibbles
    vpsrlw  ymm1, ymm0, 4          ; shift right by 4 (per word)
    vpand   ymm1, ymm1, ymm3       ; high nibbles (masked to 4 bits)
    vpand   ymm0, ymm0, ymm3       ; low nibbles

    ; Lookup hex chars via vpshufb
    vpshufb ymm4, ymm2, ymm1       ; hex chars for high nibbles
    vpshufb ymm5, ymm2, ymm0       ; hex chars for low nibbles

    ; Interleave within each 128-bit lane, then extract/store
    ; Lane 0: interleave low bytes
    vpunpcklbw ymm0, ymm4, ymm5    ; interleave low 8 bytes of each lane
    vpunpckhbw ymm1, ymm4, ymm5    ; interleave high 8 bytes of each lane

    ; ymm0 = [lane0_lo_interleaved | lane1_lo_interleaved]
    ; ymm1 = [lane0_hi_interleaved | lane1_hi_interleaved]
    ; We need: lane0_lo, lane0_hi, lane1_lo, lane1_hi

    ; Extract 128-bit halves and store in correct order
    vextracti128 xmm6, ymm0, 1     ; lane1_lo_interleaved
    vextracti128 xmm7, ymm1, 1     ; lane1_hi_interleaved

    ; Store: lane0 low, lane0 high, lane1 low, lane1 high
    vmovdqu [rcx],      xmm0       ; first 16 hex chars (bytes 0-7)
    vmovdqu [rcx + 16], xmm1       ; next 16 hex chars (bytes 8-15)
    vmovdqu [rcx + 32], xmm6       ; next 16 hex chars (bytes 16-23)
    vmovdqu [rcx + 48], xmm7       ; last 16 hex chars (bytes 24-31)

    add     rdi, 32
    add     rcx, 64
    add     rax, 64
    sub     rsi, 32
    cmp     rsi, 32
    jae     .avx2_loop

.scalar:
    vzeroupper
    test    rsi, rsi
    jz      .done

    lea     rbx, [rel hex_lut_avx2]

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
