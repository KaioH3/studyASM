; INT8 Matrix multiply (scalar) — x86_64 (NASM, System V ABI)
; void gemm_i8(const int8_t *A, const uint8_t *B, int32_t *C,
;              size_t M, size_t N, size_t K)
;   rdi = A [M×K, row-major, signed]
;   rsi = B [K×N, row-major, unsigned]
;   rdx = C [M×N, row-major, int32]
;   rcx = M
;   r8  = N
;   r9  = K
;
; C[i][j] = sum_k A[i][k] * B[k][j]
; Triple nested loop: i over M, j over N, k over K

section .text
global gemm_i8

gemm_i8:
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

    xor     rbx, rbx            ; j = 0

.loop_j:
    cmp     rbx, r14
    jae     .next_i

    ; Compute C[i][j] = sum_k A[i*K + k] * B[k*N + j]
    xor     eax, eax            ; accumulator = 0
    xor     rcx, rcx            ; k = 0

    ; A_row = A + i*K
    mov     rdi, rbp
    imul    rdi, r15
    add     rdi, r10            ; rdi = &A[i*K]

.loop_k:
    cmp     rcx, r15
    jae     .store

    ; a_val = A[i*K + k] (signed)
    movsx   r8d, byte [rdi + rcx]

    ; b_val = B[k*N + j] (unsigned)
    mov     rsi, rcx
    imul    rsi, r14
    add     rsi, rbx
    movzx   r9d, byte [r11 + rsi]

    ; accumulate
    imul    r8d, r9d
    add     eax, r8d

    inc     rcx
    jmp     .loop_k

.store:
    ; C[i*N + j] = accumulator
    mov     rsi, rbp
    imul    rsi, r14
    add     rsi, rbx
    mov     dword [r12 + rsi*4], eax

    inc     rbx
    jmp     .loop_j

.next_i:
    inc     rbp
    jmp     .loop_i

.done:
    pop     rbp
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
