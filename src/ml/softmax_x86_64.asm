; Softmax (AVX2) — x86_64 (NASM, System V ABI)
; void softmax_f32(const float *input, float *output, size_t len)
;   rdi = input (float32, read-only)
;   rsi = output (float32)
;   rdx = len
;
; Numerically stable softmax (3-pass):
;   Pass 1: max = max(input[i])
;   Pass 2: output[i] = exp(input[i] - max), sum += output[i]
;   Pass 3: output[i] /= sum
;
; Uses same polynomial exp kernel as sigmoid.
; Essential component of attention mechanism in transformers.

section .rodata
align 32
LOG2E:    times 8 dd 1.44269504089
LN2:      times 8 dd 0.693147180559945
C5:       times 8 dd 0.00833333333333
C4:       times 8 dd 0.04166666666667
C3:       times 8 dd 0.16666666666667
C2:       times 8 dd 0.5
ONE:      times 8 dd 1.0
CLAMP_HI: times 8 dd 88.0
CLAMP_LO: times 8 dd -88.0
BIAS:     times 8 dd 127
TWO:      dd 2.0
NEG_INF:  times 8 dd 0xFF800000    ; -infinity (IEEE 754)

section .text
global softmax_f32

softmax_f32:
    push    rbx
    push    r12
    push    r13
    mov     r12, rdi                ; input
    mov     r13, rsi                ; output
    mov     rbx, rdx                ; len

    ; ===== Pass 1: Find max =====
    vbroadcastss ymm0, [rel NEG_INF]    ; max = -inf
    mov     rcx, rbx
    mov     rdi, r12

.max_loop8:
    cmp     rcx, 8
    jb      .max_tail
    vmovups ymm1, [rdi]
    vmaxps  ymm0, ymm0, ymm1
    add     rdi, 32
    sub     rcx, 8
    jmp     .max_loop8

.max_tail:
    ; Horizontal max of ymm0
    vextractf128 xmm1, ymm0, 1
    vmaxps  xmm0, xmm0, xmm1
    vshufps xmm1, xmm0, xmm0, 0x0E
    vmaxps  xmm0, xmm0, xmm1
    vshufps xmm1, xmm0, xmm0, 0x01
    vmaxss  xmm0, xmm0, xmm1           ; max in xmm0[0]

    ; Scalar max for remaining elements
    test    rcx, rcx
    jz      .max_done
.max_scalar:
    vmovss  xmm1, [rdi]
    vmaxss  xmm0, xmm0, xmm1
    add     rdi, 4
    dec     rcx
    jnz     .max_scalar

.max_done:
    ; Broadcast max to ymm8 for use in pass 2
    vbroadcastss ymm8, xmm0            ; ymm8 = max (all lanes)

    ; ===== Pass 2: exp(x - max) and accumulate sum =====
    vxorps  ymm9, ymm9, ymm9           ; sum = 0
    mov     rcx, rbx
    mov     rdi, r12
    mov     rsi, r13

.exp_loop8:
    cmp     rcx, 8
    jb      .exp_tail
    vmovups ymm0, [rdi]
    vsubps  ymm0, ymm0, ymm8           ; x - max (always <= 0)

    ; Clamp (x-max is always <= 0, so only need lower bound)
    vmaxps  ymm0, ymm0, [rel CLAMP_LO]

    ; exp(x - max) using polynomial kernel
    vmulps  ymm1, ymm0, [rel LOG2E]
    vroundps ymm1, ymm1, 0
    vmulps  ymm2, ymm1, [rel LN2]
    vsubps  ymm0, ymm0, ymm2
    ; Horner exp(r) — FMA3
    vmovaps ymm3, [rel C5]
    vfmadd213ps ymm3, ymm0, [rel C4]
    vfmadd213ps ymm3, ymm0, [rel C3]
    vfmadd213ps ymm3, ymm0, [rel C2]
    vfmadd213ps ymm3, ymm0, [rel ONE]
    vfmadd213ps ymm3, ymm0, [rel ONE]
    vcvtps2dq ymm4, ymm1
    vpaddd  ymm4, ymm4, [rel BIAS]
    vpslld  ymm4, ymm4, 23
    vmulps  ymm3, ymm3, ymm4           ; exp(x - max)

    vmovups [rsi], ymm3                 ; store to output
    vaddps  ymm9, ymm9, ymm3           ; accumulate sum
    add     rdi, 32
    add     rsi, 32
    sub     rcx, 8
    jmp     .exp_loop8

.exp_tail:
    ; Horizontal sum of ymm9
    vextractf128 xmm1, ymm9, 1
    vaddps  xmm9, xmm9, xmm1
    vhaddps xmm9, xmm9, xmm9
    vhaddps xmm9, xmm9, xmm9          ; sum in xmm9[0]

    ; Scalar exp for remaining elements
    test    rcx, rcx
    jz      .exp_done
.exp_scalar:
    vmovss  xmm0, [rdi]
    vsubss  xmm0, xmm0, xmm8
    vmaxss  xmm0, xmm0, [rel CLAMP_LO]
    vmulss  xmm1, xmm0, [rel LOG2E]
    vroundss xmm1, xmm1, xmm1, 0
    vmulss  xmm2, xmm1, [rel LN2]
    vsubss  xmm0, xmm0, xmm2
    vmovss  xmm3, [rel C5]
    vfmadd213ss xmm3, xmm0, [rel C4]
    vfmadd213ss xmm3, xmm0, [rel C3]
    vfmadd213ss xmm3, xmm0, [rel C2]
    vfmadd213ss xmm3, xmm0, [rel ONE]
    vfmadd213ss xmm3, xmm0, [rel ONE]
    vcvtss2si eax, xmm1
    add     eax, 127
    shl     eax, 23
    vmovd   xmm4, eax
    vmulss  xmm3, xmm3, xmm4
    vmovss  [rsi], xmm3
    vaddss  xmm9, xmm9, xmm3
    add     rdi, 4
    add     rsi, 4
    dec     rcx
    jnz     .exp_scalar

.exp_done:
    ; ===== Pass 3: Normalize by sum — compute 1/sum once, then multiply =====
    ; Reciprocal of sum with Newton-Raphson refinement
    vrcpss  xmm10, xmm9, xmm9            ; ~12-bit 1/sum
    vmulss  xmm7, xmm9, xmm10
    vmovss  xmm6, [rel TWO]
    vsubss  xmm7, xmm6, xmm7
    vmulss  xmm10, xmm10, xmm7            ; NR refined 1/sum
    vbroadcastss ymm10, xmm10             ; broadcast inv_sum
    mov     rcx, rbx
    mov     rsi, r13

.norm_loop8:
    cmp     rcx, 8
    jb      .norm_tail
    vmovups ymm0, [rsi]
    vmulps  ymm0, ymm0, ymm10             ; multiply instead of divide
    vmovups [rsi], ymm0
    add     rsi, 32
    sub     rcx, 8
    jmp     .norm_loop8

.norm_tail:
    test    rcx, rcx
    jz      .done
.norm_scalar:
    vmovss  xmm0, [rsi]
    vmulss  xmm0, xmm0, xmm10             ; multiply by inv_sum
    vmovss  [rsi], xmm0
    add     rsi, 4
    dec     rcx
    jnz     .norm_scalar

.done:
    vzeroupper
    pop     r13
    pop     r12
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
