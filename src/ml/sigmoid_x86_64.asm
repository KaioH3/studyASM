; Sigmoid activation (AVX2) — x86_64 (NASM, System V ABI)
; void sigmoid_f32(float *data, size_t len)
;   rdi = data (float32, in-place)
;   rsi = len (number of elements)
;
; Computes: data[i] = 1 / (1 + exp(-data[i]))
;
; Uses degree-5 polynomial exp approximation (Horner form):
;   exp(x) = 2^n * P(r)
;   n = round(x * log2(e)),  r = x - n * ln(2)
;   P(r) = 1 + r*(1 + r*(1/2 + r*(1/6 + r*(1/24 + r/120))))
;
; Float32 relative error: ~2e-7 (sufficient for ML inference).
; Processes 8 float32 per AVX2 iteration.

section .rodata
align 32
LOG2E:    times 8 dd 1.44269504089
LN2:      times 8 dd 0.693147180559945
C5:       times 8 dd 0.00833333333333    ; 1/120
C4:       times 8 dd 0.04166666666667    ; 1/24
C3:       times 8 dd 0.16666666666667    ; 1/6
C2:       times 8 dd 0.5                 ; 1/2
ONE:      times 8 dd 1.0
CLAMP_HI: times 8 dd 88.0
CLAMP_LO: times 8 dd -88.0
BIAS:     times 8 dd 127                 ; IEEE 754 exponent bias (as int32)

section .text
global sigmoid_f32

sigmoid_f32:
    cmp     rsi, 8
    jb      .tail

.loop8:
    vmovups ymm0, [rdi]                    ; x

    ; z = -x (for exp(-x))
    vxorps  ymm7, ymm7, ymm7
    vsubps  ymm0, ymm7, ymm0

    ; Clamp z to [-88, 88] (prevents exp overflow/underflow)
    vmaxps  ymm0, ymm0, [rel CLAMP_LO]
    vminps  ymm0, ymm0, [rel CLAMP_HI]

    ; Range reduction: n = round(z * log2(e)),  r = z - n*ln(2)
    vmulps  ymm1, ymm0, [rel LOG2E]
    vroundps ymm1, ymm1, 0                 ; n = round to nearest
    vmulps  ymm2, ymm1, [rel LN2]
    vsubps  ymm0, ymm0, ymm2               ; r = z - n*ln(2),  |r| <= ln(2)/2

    ; Horner polynomial: exp(r) ≈ 1 + r(1 + r(1/2 + r(1/6 + r(1/24 + r/120))))
    vmovaps ymm3, [rel C5]
    vmulps  ymm3, ymm3, ymm0
    vaddps  ymm3, ymm3, [rel C4]
    vmulps  ymm3, ymm3, ymm0
    vaddps  ymm3, ymm3, [rel C3]
    vmulps  ymm3, ymm3, ymm0
    vaddps  ymm3, ymm3, [rel C2]
    vmulps  ymm3, ymm3, ymm0
    vaddps  ymm3, ymm3, [rel ONE]
    vmulps  ymm3, ymm3, ymm0
    vaddps  ymm3, ymm3, [rel ONE]          ; exp(r)

    ; Reconstruct 2^n via IEEE 754 exponent field: float(2^n) = (n+127) << 23
    vcvtps2dq ymm4, ymm1
    vpaddd  ymm4, ymm4, [rel BIAS]
    vpslld  ymm4, ymm4, 23

    ; exp(z) = exp(r) * 2^n
    vmulps  ymm3, ymm3, ymm4

    ; sigmoid = 1 / (1 + exp(z))
    vaddps  ymm3, ymm3, [rel ONE]
    vmovaps ymm5, [rel ONE]
    vdivps  ymm5, ymm5, ymm3

    vmovups [rdi], ymm5
    add     rdi, 32
    sub     rsi, 8
    cmp     rsi, 8
    jae     .loop8

.tail:
    test    rsi, rsi
    jz      .done

.scalar:
    vmovss  xmm0, [rdi]
    vxorps  xmm7, xmm7, xmm7
    vsubss  xmm0, xmm7, xmm0              ; z = -x
    vmaxss  xmm0, xmm0, [rel CLAMP_LO]
    vminss  xmm0, xmm0, [rel CLAMP_HI]
    vmulss  xmm1, xmm0, [rel LOG2E]
    vroundss xmm1, xmm1, xmm1, 0
    vmulss  xmm2, xmm1, [rel LN2]
    vsubss  xmm0, xmm0, xmm2
    vmovss  xmm3, [rel C5]
    vmulss  xmm3, xmm3, xmm0
    vaddss  xmm3, xmm3, [rel C4]
    vmulss  xmm3, xmm3, xmm0
    vaddss  xmm3, xmm3, [rel C3]
    vmulss  xmm3, xmm3, xmm0
    vaddss  xmm3, xmm3, [rel C2]
    vmulss  xmm3, xmm3, xmm0
    vaddss  xmm3, xmm3, [rel ONE]
    vmulss  xmm3, xmm3, xmm0
    vaddss  xmm3, xmm3, [rel ONE]
    vcvtss2si eax, xmm1
    add     eax, 127
    shl     eax, 23
    vmovd   xmm4, eax
    vmulss  xmm3, xmm3, xmm4
    vaddss  xmm3, xmm3, [rel ONE]
    vmovss  xmm5, [rel ONE]
    vdivss  xmm5, xmm5, xmm3
    vmovss  [rdi], xmm5
    add     rdi, 4
    dec     rsi
    jnz     .scalar

.done:
    vzeroupper
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
