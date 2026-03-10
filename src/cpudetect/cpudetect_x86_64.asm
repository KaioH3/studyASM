; CPU feature detection via CPUID + XGETBV
; All functions return 1 if feature present, 0 otherwise

section .text

; ─── cpu_has_sse42 ───
; CPUID leaf 1, ECX bit 20
global cpu_has_sse42
cpu_has_sse42:
    push    rbx
    mov     eax, 1
    cpuid
    bt      ecx, 20            ; SSE4.2 bit
    setc    al
    movzx   eax, al
    pop     rbx
    ret

; ─── cpu_has_avx2 ───
; CPUID leaf 7 subleaf 0, EBX bit 5
; Also requires OS XSAVE support: CPUID.1:ECX bit 27 + XGETBV XCR0 bits 1,2
global cpu_has_avx2
cpu_has_avx2:
    push    rbx

    ; First check OSXSAVE (CPUID.1:ECX[27])
    mov     eax, 1
    cpuid
    bt      ecx, 27            ; OSXSAVE
    jnc     .avx2_no

    ; Check XCR0 for SSE + AVX state (bits 1 and 2)
    xor     ecx, ecx
    xgetbv
    and     eax, 0x06          ; bits 1,2
    cmp     eax, 0x06
    jne     .avx2_no

    ; Check AVX2 (CPUID.7.0:EBX[5])
    mov     eax, 7
    xor     ecx, ecx
    cpuid
    bt      ebx, 5
    setc    al
    movzx   eax, al
    pop     rbx
    ret

.avx2_no:
    xor     eax, eax
    pop     rbx
    ret

; ─── cpu_has_aesni ───
; CPUID leaf 1, ECX bit 25
global cpu_has_aesni
cpu_has_aesni:
    push    rbx
    mov     eax, 1
    cpuid
    bt      ecx, 25            ; AES-NI bit
    setc    al
    movzx   eax, al
    pop     rbx
    ret

; ─── cpu_has_sha ───
; CPUID leaf 7 subleaf 0, EBX bit 29
global cpu_has_sha
cpu_has_sha:
    push    rbx
    mov     eax, 7
    xor     ecx, ecx
    cpuid
    bt      ebx, 29            ; SHA-NI bit
    setc    al
    movzx   eax, al
    pop     rbx
    ret

; ─── cpu_has_vnni ───
; AVX-VNNI: CPUID leaf 7 subleaf 1, EAX bit 4
global cpu_has_vnni
cpu_has_vnni:
    push    rbx

    ; Check max subleaf count for leaf 7
    mov     eax, 7
    xor     ecx, ecx
    cpuid
    ; eax = max subleaf for leaf 7
    test    eax, eax
    jz      .vnni_no            ; subleaf 1 not supported

    ; Query subleaf 1
    mov     eax, 7
    mov     ecx, 1
    cpuid
    bt      eax, 4             ; AVX-VNNI bit
    setc    al
    movzx   eax, al
    pop     rbx
    ret

.vnni_no:
    xor     eax, eax
    pop     rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
