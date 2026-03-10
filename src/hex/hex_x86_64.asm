; Hex encode/decode — x86_64 (NASM, System V ABI)
;
; size_t  hex_encode(const uint8_t *data, size_t len, char *out)
;   rdi = data, rsi = len, rdx = out
;   returns output length in rax
;
; ssize_t hex_decode(const char *hex, size_t len, uint8_t *out)
;   rdi = hex, rsi = len, rdx = out
;   returns bytes written in rax, or -1 on error

section .rodata
hex_table: db "0123456789abcdef"

section .text
global hex_encode
global hex_decode

; ===== hex_encode =====
hex_encode:
    push    rbx
    mov     rcx, rdx                ; rcx = out pointer
    lea     rbx, [rel hex_table]    ; hex lookup table
    xor     eax, eax                ; output count = 0
    test    rsi, rsi
    jz      .encode_done

.encode_loop:
    movzx   edx, byte [rdi]        ; load input byte
    mov     r8d, edx
    shr     r8d, 4                  ; high nibble
    and     edx, 0x0f               ; low nibble

    movzx   r8d, byte [rbx + r8]   ; hex char for high nibble
    mov     byte [rcx], r8b
    movzx   edx, byte [rbx + rdx]  ; hex char for low nibble
    mov     byte [rcx + 1], dl

    add     rcx, 2
    add     rax, 2
    inc     rdi
    dec     rsi
    jnz     .encode_loop

.encode_done:
    pop     rbx
    ret

; ===== hex_decode =====
hex_decode:
    push    rbx
    push    r12
    mov     r12, rdx                ; r12 = out pointer

    ; Check for odd length
    test    rsi, 1
    jnz     .decode_error

    xor     eax, eax                ; output count = 0
    test    rsi, rsi
    jz      .decode_done

.decode_loop:
    movzx   ecx, byte [rdi]        ; high hex char
    call    .hex_digit
    cmp     ebx, -1
    je      .decode_error
    shl     ebx, 4                  ; high nibble << 4
    mov     r8d, ebx

    movzx   ecx, byte [rdi + 1]    ; low hex char
    call    .hex_digit
    cmp     ebx, -1
    je      .decode_error
    or      r8d, ebx               ; combine nibbles

    mov     byte [r12], r8b
    inc     r12
    inc     rax
    add     rdi, 2
    sub     rsi, 2
    jnz     .decode_loop

.decode_done:
    pop     r12
    pop     rbx
    ret

.decode_error:
    mov     rax, -1
    pop     r12
    pop     rbx
    ret

; Convert hex ASCII in ecx to value in ebx (0-15), or -1 on error
.hex_digit:
    cmp     ecx, '0'
    jb      .hex_invalid
    cmp     ecx, '9'
    jbe     .hex_09
    cmp     ecx, 'a'
    jb      .hex_try_upper
    cmp     ecx, 'f'
    jbe     .hex_af
    jmp     .hex_invalid

.hex_try_upper:
    cmp     ecx, 'A'
    jb      .hex_invalid
    cmp     ecx, 'F'
    ja      .hex_invalid
    lea     ebx, [ecx - 'A' + 10]
    ret

.hex_09:
    lea     ebx, [ecx - '0']
    ret

.hex_af:
    lea     ebx, [ecx - 'a' + 10]
    ret

.hex_invalid:
    mov     ebx, -1
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
