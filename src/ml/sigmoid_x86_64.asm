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
TWO:      times 8 dd 2.0                 ; for Newton-Raphson reciprocal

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
    ; Uses FMA3 (available on all AVX2 CPUs: Intel Haswell+ 2013, AMD Piledriver+ 2012)
    vmovaps ymm3, [rel C5]
    vfmadd213ps ymm3, ymm0, [rel C4]       ; c5*r + c4
    vfmadd213ps ymm3, ymm0, [rel C3]       ; (...)*r + c3
    vfmadd213ps ymm3, ymm0, [rel C2]       ; (...)*r + c2
    vfmadd213ps ymm3, ymm0, [rel ONE]      ; (...)*r + 1
    vfmadd213ps ymm3, ymm0, [rel ONE]      ; exp(r)

    ; Reconstruct 2^n via IEEE 754 exponent field: float(2^n) = (n+127) << 23
    vcvtps2dq ymm4, ymm1
    vpaddd  ymm4, ymm4, [rel BIAS]
    vpslld  ymm4, ymm4, 23

    ; exp(z) = exp(r) * 2^n
    vmulps  ymm3, ymm3, ymm4

    ; sigmoid = 1 / (1 + exp(z)) — reciprocal approx + Newton-Raphson (~23-bit)
    vaddps  ymm3, ymm3, [rel ONE]         ; denom = 1 + exp(z)
    vrcpps  ymm5, ymm3                    ; ~12-bit 1/denom
    vmovaps ymm7, [rel TWO]               ; 2.0
    vfnmadd231ps ymm7, ymm3, ymm5         ; 2 - d*y (ymm7 = TWO - denom*y)
    vmulps  ymm5, ymm5, ymm7              ; y*(2-d*y) ≈ 23-bit 1/denom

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
    vrcpss  xmm5, xmm5, xmm3              ; ~12-bit 1/denom
    vmovss  xmm7, [rel TWO]
    vfnmadd231ss xmm7, xmm3, xmm5         ; 2 - d*y
    vmulss  xmm5, xmm5, xmm7              ; NR refined 1/denom
    vmovss  [rdi], xmm5
    add     rdi, 4
    dec     rsi
    jnz     .scalar

.done:
    vzeroupper
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
