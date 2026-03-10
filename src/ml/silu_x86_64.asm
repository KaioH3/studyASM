; SiLU/Swish activation (AVX2) — x86_64 (NASM, System V ABI)
; void silu_f32(float *data, size_t len)
;   rdi = data (float32, in-place)
;   rsi = len
;
; Computes: data[i] = data[i] * sigmoid(data[i])
;                    = x / (1 + exp(-x))
;
; Used in LLaMA, Mistral, and other modern LLMs.
; Same polynomial exp kernel as sigmoid_f32.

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
TWO:      times 8 dd 2.0

section .text
global silu_f32

silu_f32:
    cmp     rsi, 8
    jb      .tail

.loop8:
    vmovups ymm6, [rdi]                    ; save original x

    ; z = -x
    vxorps  ymm7, ymm7, ymm7
    vsubps  ymm0, ymm7, ymm6

    ; Clamp and range-reduce (same as sigmoid)
    vmaxps  ymm0, ymm0, [rel CLAMP_LO]
    vminps  ymm0, ymm0, [rel CLAMP_HI]
    vmulps  ymm1, ymm0, [rel LOG2E]
    vroundps ymm1, ymm1, 0
    vmulps  ymm2, ymm1, [rel LN2]
    vsubps  ymm0, ymm0, ymm2

    ; Horner exp(r) — FMA3 (all AVX2 CPUs have FMA3)
    vmovaps ymm3, [rel C5]
    vfmadd213ps ymm3, ymm0, [rel C4]
    vfmadd213ps ymm3, ymm0, [rel C3]
    vfmadd213ps ymm3, ymm0, [rel C2]
    vfmadd213ps ymm3, ymm0, [rel ONE]
    vfmadd213ps ymm3, ymm0, [rel ONE]

    ; 2^n
    vcvtps2dq ymm4, ymm1
    vpaddd  ymm4, ymm4, [rel BIAS]
    vpslld  ymm4, ymm4, 23
    vmulps  ymm3, ymm3, ymm4               ; exp(-x)

    ; silu = x * sigmoid(x) = x / (1 + exp(-x)) — reciprocal + NR
    vaddps  ymm3, ymm3, [rel ONE]          ; denom = 1 + exp(-x)
    vrcpps  ymm5, ymm3                     ; ~12-bit 1/denom
    vmovaps ymm7, [rel TWO]
    vfnmadd231ps ymm7, ymm3, ymm5          ; 2 - d*y
    vmulps  ymm5, ymm5, ymm7              ; NR refined 1/denom
    vmulps  ymm5, ymm6, ymm5              ; x * 1/denom

    vmovups [rdi], ymm5
    add     rdi, 32
    sub     rsi, 8
    cmp     rsi, 8
    jae     .loop8

.tail:
    test    rsi, rsi
    jz      .done

.scalar:
    vmovss  xmm6, [rdi]                    ; save x
    vxorps  xmm7, xmm7, xmm7
    vsubss  xmm0, xmm7, xmm6
    vmaxss  xmm0, xmm0, [rel CLAMP_LO]
    vminss  xmm0, xmm0, [rel CLAMP_HI]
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
    vaddss  xmm3, xmm3, [rel ONE]           ; denom
    vrcpss  xmm5, xmm5, xmm3
    vmovss  xmm7, [rel TWO]
    vfnmadd231ss xmm7, xmm3, xmm5         ; 2 - d*y
    vmulss  xmm5, xmm5, xmm7
    vmulss  xmm5, xmm6, xmm5              ; x * 1/denom
    vmovss  [rdi], xmm5
    add     rdi, 4
    dec     rsi
    jnz     .scalar

.done:
    vzeroupper
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
