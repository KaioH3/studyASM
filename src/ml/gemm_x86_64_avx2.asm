; AVX2 GEMM INT8 — x86_64 (NASM, System V ABI)
; void gemm_i8_simd(const int8_t *A, const uint8_t *B, int32_t *C,
;                    size_t M, size_t N, size_t K)
;   rdi = A [M×K, row-major, signed]
;   rsi = B [K×N, row-major, unsigned]
;   rdx = C [M×N, row-major, int32]
;   rcx = M
;   r8  = N
;   r9  = K
;
; Vectorizes along the N dimension: processes 8 output columns per iteration.
; For each element C[i][j..j+7], broadcasts A[i][k] to 8 int32 lanes and
; multiplies by B[k][j..j+7] (zero-extended from uint8 to int32).
;
; Key instructions:
;   vpbroadcastd  — replicate A[i][k] across 8 lanes
;   vpmovzxbd     — zero-extend 8 × uint8 → 8 × int32
;   vpmulld       — 8 × int32 parallel multiply
;
; Speedup: ~8x over scalar (8 outputs per k iteration vs 1)

section .text
global gemm_i8_simd

gemm_i8_simd:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    rbp

    mov     r10, rdi            ; A
    mov     r11, rsi            ; B
    mov     r12, rdx            ; C
    mov     r13, rcx            ; M
    mov     r14, r8             ; N
    mov     r15, r9             ; K

    xor     rbp, rbp            ; i = 0

.loop_i:
    cmp     rbp, r13
    jae     .done

    ; a_row = A + i*K
    mov     rax, rbp
    imul    rax, r15
    lea     rdi, [r10 + rax]    ; rdi = &A[i*K]

    ; c_row = C + i*N*4
    mov     rax, rbp
    imul    rax, r14
    lea     rsi, [r12 + rax*4]  ; rsi = &C[i*N] (int32 stride)

    xor     rbx, rbx            ; j = 0

.loop_j8:
    ; Need at least 8 columns remaining
    lea     rax, [rbx + 8]
    cmp     rax, r14
    ja      .tail_j

    vpxor   ymm0, ymm0, ymm0   ; acc = 0

    ; b_col = B + j (start at row 0, column j)
    lea     r8, [r11 + rbx]    ; r8 walks down column j of B
    xor     rcx, rcx            ; k = 0

.loop_k:
    cmp     rcx, r15
    jae     .store8

    ; Broadcast A[i*K + k] (signed byte → int32) to all 8 lanes
    movsx   eax, byte [rdi + rcx]
    vmovd   xmm1, eax
    vpbroadcastd ymm1, xmm1

    ; Load B[k*N + j .. j+7]: 8 unsigned bytes → 8 int32
    vpmovzxbd ymm2, qword [r8]

    ; Multiply and accumulate
    vpmulld ymm2, ymm1, ymm2
    vpaddd  ymm0, ymm0, ymm2

    add     r8, r14             ; b_col += N (advance to next row of B)
    inc     rcx
    jmp     .loop_k

.store8:
    ; Store 8 int32 results to C[i*N + j .. j+7]
    vmovdqu [rsi + rbx*4], ymm0

    add     rbx, 8
    jmp     .loop_j8

.tail_j:
    ; Scalar cleanup for remaining columns (fewer than 8)
    cmp     rbx, r14
    jae     .next_i

    xor     edx, edx            ; accumulator = 0
    lea     r8, [r11 + rbx]    ; b_col = B + j
    xor     rcx, rcx            ; k = 0

.scalar_k:
    cmp     rcx, r15
    jae     .scalar_store

    movsx   eax, byte [rdi + rcx]      ; A[i*K + k] (signed)
    movzx   r9d, byte [r8]             ; B[k*N + j] (unsigned)
    imul    eax, r9d
    add     edx, eax

    add     r8, r14                     ; b_col += N
    inc     rcx
    jmp     .scalar_k

.scalar_store:
    mov     dword [rsi + rbx*4], edx
    inc     rbx
    jmp     .tail_j

.next_i:
    inc     rbp
    jmp     .loop_i

.done:
    vzeroupper
    pop     rbp
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
