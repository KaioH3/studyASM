; LayerNorm (AVX2) — x86_64 (NASM, System V ABI)
; void layernorm_f32(const float *input, float *output,
;                     const float *gamma, const float *beta,
;                     size_t len, float eps)
;   rdi = input, rsi = output, rdx = gamma, rcx = beta
;   r8 = len, xmm0 = eps
;
; output[i] = gamma[i] * (input[i] - mean) / sqrt(var + eps) + beta[i]
;
; 3-pass algorithm:
;   Pass 1: mean = sum(input) / len
;   Pass 2: var = sum((input - mean)²) / len
;   Pass 3: output[i] = gamma[i] * (input[i] - mean) * rsqrt(var+eps) + beta[i]
;
; Core component of transformer blocks (pre-norm or post-norm).

section .text
global layernorm_f32

layernorm_f32:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r10, rdi                ; input
    mov     r11, rsi                ; output
    mov     r12, rdx                ; gamma
    mov     r13, rcx                ; beta
    mov     r14, r8                 ; len
    vmovss  xmm15, xmm0            ; eps (save in xmm15)

    ; ===== Pass 1: Compute mean =====
    vxorps  ymm0, ymm0, ymm0       ; sum = 0
    mov     rcx, r14
    mov     rdi, r10

.mean_loop8:
    cmp     rcx, 8
    jb      .mean_tail
    vaddps  ymm0, ymm0, [rdi]
    add     rdi, 32
    sub     rcx, 8
    jmp     .mean_loop8

.mean_tail:
    ; Horizontal sum
    vextractf128 xmm1, ymm0, 1
    vaddps  xmm0, xmm0, xmm1
    vhaddps xmm0, xmm0, xmm0
    vhaddps xmm0, xmm0, xmm0       ; sum in xmm0[0]

    test    rcx, rcx
    jz      .mean_done
.mean_scalar:
    vaddss  xmm0, xmm0, [rdi]
    add     rdi, 4
    dec     rcx
    jnz     .mean_scalar

.mean_done:
    ; mean = sum / len
    vcvtsi2ss xmm1, xmm1, r14d
    vdivss  xmm0, xmm0, xmm1
    vbroadcastss ymm8, xmm0        ; ymm8 = mean (all lanes)

    ; ===== Pass 2: Compute variance =====
    vxorps  ymm0, ymm0, ymm0       ; var_sum = 0
    mov     rcx, r14
    mov     rdi, r10

.var_loop8:
    cmp     rcx, 8
    jb      .var_tail
    vmovups ymm1, [rdi]
    vsubps  ymm1, ymm1, ymm8       ; x - mean
    vmulps  ymm1, ymm1, ymm1       ; (x - mean)²
    vaddps  ymm0, ymm0, ymm1
    add     rdi, 32
    sub     rcx, 8
    jmp     .var_loop8

.var_tail:
    vextractf128 xmm1, ymm0, 1
    vaddps  xmm0, xmm0, xmm1
    vhaddps xmm0, xmm0, xmm0
    vhaddps xmm0, xmm0, xmm0

    test    rcx, rcx
    jz      .var_done
.var_scalar:
    vmovss  xmm1, [rdi]
    vsubss  xmm1, xmm1, xmm8
    vmulss  xmm1, xmm1, xmm1
    vaddss  xmm0, xmm0, xmm1
    add     rdi, 4
    dec     rcx
    jnz     .var_scalar

.var_done:
    ; var = var_sum / len
    vcvtsi2ss xmm1, xmm1, r14d
    vdivss  xmm0, xmm0, xmm1

    ; inv_std = 1 / sqrt(var + eps) — vrsqrtss + Newton-Raphson
    vaddss  xmm0, xmm0, xmm15      ; x = var + eps
    vrsqrtss xmm1, xmm0, xmm0      ; y ≈ 12-bit 1/sqrt(x)
    ; NR: y' = y * (1.5 - 0.5*x*y²)
    vmulss  xmm2, xmm0, xmm1       ; x*y
    vmulss  xmm2, xmm2, xmm1       ; x*y²
    mov     eax, 0x3F000000         ; 0.5f
    vmovd   xmm3, eax
    vmulss  xmm2, xmm2, xmm3       ; 0.5*x*y²
    mov     eax, 0x3FC00000         ; 1.5f
    vmovd   xmm3, eax
    vsubss  xmm2, xmm3, xmm2       ; 1.5 - 0.5*x*y²
    vmulss  xmm0, xmm1, xmm2       ; refined rsqrt
    vbroadcastss ymm9, xmm0        ; ymm9 = inv_std

    ; ===== Pass 3: Normalize, scale, shift =====
    mov     rcx, r14
    mov     rdi, r10
    mov     rsi, r11

.norm_loop8:
    cmp     rcx, 8
    jb      .norm_tail
    vmovups ymm0, [rdi]
    vsubps  ymm0, ymm0, ymm8       ; x - mean
    vmulps  ymm0, ymm0, ymm9       ; * inv_std
    vmovups ymm1, [r12]             ; gamma
    vmulps  ymm0, ymm0, ymm1       ; * gamma
    vmovups ymm2, [r13]             ; beta
    vaddps  ymm0, ymm0, ymm2       ; + beta
    vmovups [rsi], ymm0
    add     rdi, 32
    add     rsi, 32
    add     r12, 32
    add     r13, 32
    sub     rcx, 8
    jmp     .norm_loop8

.norm_tail:
    test    rcx, rcx
    jz      .done
.norm_scalar:
    vmovss  xmm0, [rdi]
    vsubss  xmm0, xmm0, xmm8
    vmulss  xmm0, xmm0, xmm9
    vmovss  xmm1, [r12]
    vmulss  xmm0, xmm0, xmm1
    vmovss  xmm2, [r13]
    vaddss  xmm0, xmm0, xmm2
    vmovss  [rsi], xmm0
    add     rdi, 4
    add     rsi, 4
    add     r12, 4
    add     r13, 4
    dec     rcx
    jnz     .norm_scalar

.done:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
