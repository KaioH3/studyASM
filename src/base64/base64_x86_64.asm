; Base64 encode/decode (RFC 4648) — x86_64 (NASM, System V ABI)
;
; size_t  base64_encode(const uint8_t *data, size_t len, char *out)
; ssize_t base64_decode(const char *b64, size_t len, uint8_t *out)

section .rodata
b64_table: db "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

; Decode table: 256 bytes, 0xFF = invalid
; Initialized in .data for clarity
section .data
align 16
b64_decode_table:
    ; 0x00-0x1F: invalid
    times 43 db 0xFF
    db 62                           ; '+' = 0x2B
    times 3 db 0xFF
    db 63                           ; '/' = 0x2F
    db 52, 53, 54, 55, 56, 57, 58, 59, 60, 61  ; '0'-'9' = 52-61
    times 7 db 0xFF
    db 0, 1, 2, 3, 4, 5, 6, 7, 8, 9            ; 'A'-'J'
    db 10, 11, 12, 13, 14, 15, 16, 17, 18, 19  ; 'K'-'T'
    db 20, 21, 22, 23, 24, 25                   ; 'U'-'Z'
    times 6 db 0xFF
    db 26, 27, 28, 29, 30, 31, 32, 33, 34, 35  ; 'a'-'j'
    db 36, 37, 38, 39, 40, 41, 42, 43, 44, 45  ; 'k'-'t'
    db 46, 47, 48, 49, 50, 51                   ; 'u'-'z'
    times 133 db 0xFF

section .text
global base64_encode
global base64_decode

; ===== base64_encode =====
; rdi = data, rsi = len, rdx = out
base64_encode:
    push    rbx
    push    r12
    push    r13

    mov     r12, rdx                ; r12 = out
    lea     rbx, [rel b64_table]
    xor     r13d, r13d              ; output count

    ; Process 3-byte groups
.encode_3:
    cmp     rsi, 3
    jb      .encode_remainder

    movzx   eax, byte [rdi]
    movzx   ecx, byte [rdi + 1]
    movzx   edx, byte [rdi + 2]

    ; Combine 3 bytes into 24-bit value
    shl     eax, 16
    shl     ecx, 8
    or      eax, ecx
    or      eax, edx

    ; Extract 4 x 6-bit indices
    mov     ecx, eax
    shr     ecx, 18
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12], cl

    mov     ecx, eax
    shr     ecx, 12
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12 + 1], cl

    mov     ecx, eax
    shr     ecx, 6
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12 + 2], cl

    mov     ecx, eax
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12 + 3], cl

    add     rdi, 3
    sub     rsi, 3
    add     r12, 4
    add     r13, 4
    jmp     .encode_3

.encode_remainder:
    test    rsi, rsi
    jz      .encode_done

    cmp     rsi, 1
    je      .encode_1byte

    ; 2 bytes remaining
    movzx   eax, byte [rdi]
    movzx   ecx, byte [rdi + 1]
    shl     eax, 16
    shl     ecx, 8
    or      eax, ecx

    mov     ecx, eax
    shr     ecx, 18
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12], cl

    mov     ecx, eax
    shr     ecx, 12
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12 + 1], cl

    mov     ecx, eax
    shr     ecx, 6
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12 + 2], cl

    mov     byte [r12 + 3], '='

    add     r12, 4
    add     r13, 4
    jmp     .encode_done

.encode_1byte:
    movzx   eax, byte [rdi]
    shl     eax, 16

    mov     ecx, eax
    shr     ecx, 18
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12], cl

    mov     ecx, eax
    shr     ecx, 12
    and     ecx, 0x3F
    movzx   ecx, byte [rbx + rcx]
    mov     byte [r12 + 1], cl

    mov     byte [r12 + 2], '='
    mov     byte [r12 + 3], '='

    add     r13, 4

.encode_done:
    mov     rax, r13
    pop     r13
    pop     r12
    pop     rbx
    ret

; ===== base64_decode =====
; rdi = b64 string, rsi = len, rdx = out
base64_decode:
    push    rbx
    push    r12
    push    r13
    push    r14

    mov     r12, rdx                ; r12 = out
    lea     rbx, [rel b64_decode_table]
    xor     r13d, r13d              ; output count

    ; Strip trailing padding for length check
    test    rsi, rsi
    jz      .decode_done

.decode_4:
    cmp     rsi, 4
    jb      .decode_error           ; partial block without padding = error

    ; Load 4 chars and decode
    movzx   eax, byte [rdi]
    movzx   eax, byte [rbx + rax]
    cmp     al, 0xFF
    je      .decode_error
    mov     r14d, eax               ; val0

    movzx   eax, byte [rdi + 1]
    movzx   eax, byte [rbx + rax]
    cmp     al, 0xFF
    je      .decode_error
    shl     r14d, 6
    or      r14d, eax               ; val0<<6 | val1

    ; Check for padding in positions 2,3
    movzx   ecx, byte [rdi + 2]
    cmp     cl, '='
    je      .decode_pad2

    movzx   eax, byte [rbx + rcx]
    cmp     al, 0xFF
    je      .decode_error
    shl     r14d, 6
    or      r14d, eax               ; val0<<12 | val1<<6 | val2

    movzx   ecx, byte [rdi + 3]
    cmp     cl, '='
    je      .decode_pad1

    movzx   eax, byte [rbx + rcx]
    cmp     al, 0xFF
    je      .decode_error
    shl     r14d, 6
    or      r14d, eax               ; full 24-bit value

    ; Output 3 bytes
    mov     eax, r14d
    shr     eax, 16
    mov     byte [r12], al
    mov     eax, r14d
    shr     eax, 8
    mov     byte [r12 + 1], al
    mov     byte [r12 + 2], r14b

    add     r12, 3
    add     r13, 3
    add     rdi, 4
    sub     rsi, 4
    test    rsi, rsi
    jnz     .decode_4
    jmp     .decode_done

.decode_pad1:
    ; Position 3 is '=', output 2 bytes
    mov     eax, r14d
    shr     eax, 10
    mov     byte [r12], al
    mov     eax, r14d
    shr     eax, 2
    mov     byte [r12 + 1], al
    add     r13, 2
    jmp     .decode_done

.decode_pad2:
    ; Positions 2,3 are '=', output 1 byte
    mov     eax, r14d
    shr     eax, 4
    mov     byte [r12], al
    add     r13, 1
    jmp     .decode_done

.decode_done:
    mov     rax, r13
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.decode_error:
    mov     rax, -1
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
