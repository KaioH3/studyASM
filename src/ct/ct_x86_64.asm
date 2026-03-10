; Constant-time crypto primitives — x86_64 (NASM, System V ABI)
; No branches, no data-dependent memory access.

section .text
global ct_select_u64
global ct_is_zero
global ct_eq
global ct_select_buf
global ct_lookup
global ct_is_negative

; uint64_t ct_select_u64(uint64_t a, uint64_t b, uint64_t flag)
;   rdi = a, rsi = b, rdx = flag
;   returns a if flag==0, b if flag==1
ct_select_u64:
    ; Normalize flag to 0 or 1, then use cmov
    test    rdx, rdx
    cmovnz  rdi, rsi            ; if flag != 0, result = b
    mov     rax, rdi
    ret

; uint64_t ct_is_zero(uint64_t x)
;   rdi = x
;   returns 1 if x==0, 0 otherwise
ct_is_zero:
    test    rdi, rdi
    sete    al                  ; al = 1 if ZF set (x==0)
    movzx   eax, al             ; zero-extend to rax
    ret

; uint64_t ct_eq(const uint8_t *a, const uint8_t *b, size_t len)
;   rdi = a, rsi = b, rdx = len
;   returns 1 if equal, 0 if not — constant-time, no early exit
ct_eq:
    xor     ecx, ecx            ; accumulator = 0
    test    rdx, rdx
    jz      .eq_done

.eq_loop:
    movzx   eax, byte [rdi]
    xor     al, byte [rsi]      ; diff = a[i] ^ b[i]
    or      cl, al              ; accumulate differences
    inc     rdi
    inc     rsi
    dec     rdx
    jnz     .eq_loop

.eq_done:
    ; cl == 0 iff all bytes matched
    test    cl, cl
    sete    al
    movzx   eax, al
    ret

; void ct_select_buf(uint8_t *out, const uint8_t *a, const uint8_t *b,
;                    size_t len, uint64_t flag)
;   rdi = out, rsi = a, rdx = b, rcx = len, r8 = flag
ct_select_buf:
    ; Create mask: flag==0 → mask=0x00, flag!=0 → mask=0xFF
    neg     r8                  ; if flag was nonzero, CF=1 and r8 becomes negative
    sbb     r9, r9              ; r9 = 0xFFFFFFFF... if CF, else 0
                                ; r9 is the mask for b; ~r9 is the mask for a
    test    rcx, rcx
    jz      .selbuf_done

.selbuf_loop:
    movzx   eax, byte [rsi]    ; a[i]
    movzx   r10d, byte [rdx]   ; b[i]
    ; out = (a & ~mask) | (b & mask)
    xor     eax, r10d           ; a ^ b
    and     eax, r9d            ; (a ^ b) & mask
    xor     eax, [rsi]          ; ((a ^ b) & mask) ^ a
    ; When mask=0: (a^b)&0 = 0, 0^a = a
    ; When mask=FF: (a^b)&FF = a^b, (a^b)^a = b
    mov     byte [rdi], al
    inc     rdi
    inc     rsi
    inc     rdx
    dec     rcx
    jnz     .selbuf_loop

.selbuf_done:
    ret

; void ct_lookup(uint8_t *out, const uint8_t *table, size_t index,
;                size_t n_entries, size_t entry_size)
;   rdi = out, rsi = table, rdx = index, rcx = n_entries, r8 = entry_size
;   Scans ALL entries always; copies matching entry byte-by-byte using masks
ct_lookup:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi            ; out
    mov     r13, rsi            ; table
    mov     r14, rdx            ; target index
    mov     r15, r8             ; entry_size

    ; Zero out the output buffer
    mov     rdi, r12
    xor     eax, eax
    mov     rbx, r15
.lookup_zero:
    test    rbx, rbx
    jz      .lookup_scan
    mov     byte [rdi], 0
    inc     rdi
    dec     rbx
    jmp     .lookup_zero

.lookup_scan:
    ; For each entry i in 0..n_entries-1
    xor     ebx, ebx            ; i = 0
    mov     rdi, r13            ; current entry pointer = table

.lookup_entry:
    cmp     rbx, rcx
    je      .lookup_done

    ; Build mask: if i == target_index → mask=0xFF, else mask=0x00
    cmp     rbx, r14
    sete    al
    movzx   eax, al
    neg     eax                 ; 0 → 0, 1 → 0xFFFFFFFF
    mov     r8d, eax            ; mask in r8d

    ; Copy entry bytes through mask: out[j] |= (entry[j] & mask)
    xor     r9, r9              ; j = 0
.lookup_byte:
    cmp     r9, r15
    je      .lookup_next
    movzx   eax, byte [rdi + r9]    ; entry[j]
    and     eax, r8d                 ; entry[j] & mask
    or      byte [r12 + r9], al     ; out[j] |= masked
    inc     r9
    jmp     .lookup_byte

.lookup_next:
    add     rdi, r15            ; advance to next entry
    inc     rbx                 ; i++
    jmp     .lookup_entry

.lookup_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

; uint64_t ct_is_negative(int64_t x)
;   rdi = x (signed)
;   returns 1 if x < 0, 0 otherwise
ct_is_negative:
    mov     rax, rdi
    shr     rax, 63             ; arithmetic: sign bit → bit 0
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
