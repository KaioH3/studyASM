; GELU activation (AVX2) — x86_64 (NASM, System V ABI)
; void gelu_f32(float *data, size_t len)
;   rdi = data (float32, in-place)
;   rsi = len
;
; Computes: gelu(x) = 0.5*x*(1 + tanh(sqrt(2/pi)*(x + 0.044715*x³)))
;
; Using the identity tanh(a) = 2*sigmoid(2a) - 1:
;   gelu(x) = x * sigmoid(2*sqrt(2/pi) * (x + 0.044715*x³))
;           = x * sigmoid(COEFF * (x + 0.044715*x³))
;   where COEFF = 2*sqrt(2/pi) ≈ 1.5957691216
;
; Used in GPT-2/3, BERT, ViT, and most transformer models.
; Same polynomial exp kernel as sigmoid_f32.

section .rodata
align 32
LOG2E:     times 8 dd 1.44269504089
LN2:       times 8 dd 0.693147180559945
C5:        times 8 dd 0.00833333333333
C4:        times 8 dd 0.04166666666667
C3:        times 8 dd 0.16666666666667
C2:        times 8 dd 0.5
ONE:       times 8 dd 1.0
CLAMP_HI:  times 8 dd 88.0
CLAMP_LO:  times 8 dd -88.0
BIAS:      times 8 dd 127
TWO:       times 8 dd 2.0
GELU_COEFF: times 8 dd 1.5957691216    ; 2*sqrt(2/pi)
GELU_CUBIC: times 8 dd 0.044715        ; cubic coefficient

section .text
global gelu_f32

gelu_f32:
    cmp     rsi, 8
    jb      .tail

.loop8:
    vmovups ymm6, [rdi]                    ; save original x

    ; Compute arg = COEFF * (x + 0.044715 * x³)
    vmulps  ymm0, ymm6, ymm6               ; x²
    vmulps  ymm0, ymm0, [rel GELU_CUBIC]   ; 0.044715 * x²
    vfmadd132ps ymm0, ymm6, ymm6           ; 0.044715*x²*x + x = x + 0.044715*x³
    vmulps  ymm0, ymm0, [rel GELU_COEFF]   ; arg = COEFF * (...)

    ; sigmoid(-arg): z = -arg
    vxorps  ymm7, ymm7, ymm7
    vsubps  ymm0, ymm7, ymm0               ; z = -arg

    ; Clamp and range-reduce
    vmaxps  ymm0, ymm0, [rel CLAMP_LO]
    vminps  ymm0, ymm0, [rel CLAMP_HI]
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

    ; 2^n
    vcvtps2dq ymm4, ymm1
    vpaddd  ymm4, ymm4, [rel BIAS]
    vpslld  ymm4, ymm4, 23
    vmulps  ymm3, ymm3, ymm4               ; exp(-arg)

    ; gelu = x * sigmoid(arg) = x / (1 + exp(-arg)) — reciprocal + NR
    vaddps  ymm3, ymm3, [rel ONE]         ; denom
    vrcpps  ymm5, ymm3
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
    ; arg = COEFF * (x + 0.044715*x³)
    vmulss  xmm0, xmm6, xmm6             ; x²
    vmulss  xmm0, xmm0, [rel GELU_CUBIC] ; 0.044715*x²
    vfmadd132ss xmm0, xmm6, xmm6         ; 0.044715*x²*x + x
    vmulss  xmm0, xmm0, [rel GELU_COEFF]
    ; z = -arg
    vxorps  xmm7, xmm7, xmm7
    vsubss  xmm0, xmm7, xmm0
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
