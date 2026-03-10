; CRC-32 Hardware — x86_64 (NASM, SSE4.2)
; uint32_t crc32_hash_simd(const uint8_t *data, size_t len)
;   rdi = data, rsi = len
;   returns CRC-32 in eax
;
; Uses SSE4.2 crc32 instruction for hardware-accelerated CRC-32C.
; NOTE: The SSE4.2 crc32 instruction computes CRC-32C (Castagnoli, poly 0x1EDC6F41),
; NOT the IEEE 802.3 CRC-32 (poly 0xEDB88320). This is by design — CRC-32C is
; used by iSCSI, ext4, and many modern protocols. The function name reflects
; hardware acceleration, and results will differ from the software crc32_hash.

section .text
global crc32_hash_simd

crc32_hash_simd:
    mov     eax, 0xFFFFFFFF     ; crc = ~0
    test    rsi, rsi
    jz      .finalize

    ; Process 8 bytes at a time
    cmp     rsi, 8
    jb      .byte_loop

.qword_loop:
    crc32   rax, qword [rdi]    ; CRC-32C of 8 bytes
    add     rdi, 8
    sub     rsi, 8
    cmp     rsi, 8
    jae     .qword_loop

.byte_loop:
    test    rsi, rsi
    jz      .finalize
    crc32   eax, byte [rdi]     ; CRC-32C of 1 byte
    inc     rdi
    dec     rsi
    jnz     .byte_loop

.finalize:
    not     eax
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
