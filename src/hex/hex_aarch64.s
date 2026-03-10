// Hex encode/decode — AArch64 (GAS, AAPCS64)
//
// size_t  hex_encode(const uint8_t *data, size_t len, char *out)
//   x0 = data, x1 = len, x2 = out → returns output length in x0
//
// ssize_t hex_decode(const char *hex, size_t len, uint8_t *out)
//   x0 = hex, x1 = len, x2 = out → returns bytes written or -1

    .text

// ===== hex_encode =====
    .global hex_encode
    .type   hex_encode, %function

hex_encode:
    mov     x3, x2                  // x3 = out pointer
    mov     x4, #0                  // output count
    cbz     x1, .Lencode_done

    adr     x5, .Lhex_table

.Lencode_loop:
    ldrb    w6, [x0], #1            // input byte
    lsr     w7, w6, #4              // high nibble
    and     w6, w6, #0x0f           // low nibble

    ldrb    w7, [x5, x7]            // hex char for high
    strb    w7, [x3], #1
    ldrb    w6, [x5, x6]            // hex char for low
    strb    w6, [x3], #1

    add     x4, x4, #2
    subs    x1, x1, #1
    b.ne    .Lencode_loop

.Lencode_done:
    mov     x0, x4
    ret

    .size   hex_encode, . - hex_encode

// ===== hex_decode =====
    .global hex_decode
    .type   hex_decode, %function

hex_decode:
    // Check odd length
    tst     x1, #1
    b.ne    .Ldecode_error

    mov     x3, x2                  // x3 = out pointer
    mov     x4, #0                  // output count
    cbz     x1, .Ldecode_done

.Ldecode_loop:
    // Decode high nibble
    ldrb    w5, [x0], #1
    // Inline hex char → value for high nibble
    cmp     w5, #'0'
    b.lo    .Ldecode_error
    cmp     w5, #'9'
    b.ls    .Lhigh_09
    cmp     w5, #'A'
    b.lo    .Ldecode_error
    cmp     w5, #'F'
    b.ls    .Lhigh_AF
    cmp     w5, #'a'
    b.lo    .Ldecode_error
    cmp     w5, #'f'
    b.hi    .Ldecode_error
    sub     w5, w5, #'a' - 10
    b       .Lhigh_done
.Lhigh_09:
    sub     w5, w5, #'0'
    b       .Lhigh_done
.Lhigh_AF:
    sub     w5, w5, #'A' - 10

.Lhigh_done:
    lsl     w6, w5, #4              // high nibble << 4

    // Decode low nibble
    ldrb    w5, [x0], #1
    cmp     w5, #'0'
    b.lo    .Ldecode_error
    cmp     w5, #'9'
    b.ls    .Llow_09
    cmp     w5, #'A'
    b.lo    .Ldecode_error
    cmp     w5, #'F'
    b.ls    .Llow_AF
    cmp     w5, #'a'
    b.lo    .Ldecode_error
    cmp     w5, #'f'
    b.hi    .Ldecode_error
    sub     w5, w5, #'a' - 10
    b       .Llow_done
.Llow_09:
    sub     w5, w5, #'0'
    b       .Llow_done
.Llow_AF:
    sub     w5, w5, #'A' - 10

.Llow_done:
    orr     w6, w6, w5              // combine nibbles
    strb    w6, [x3], #1
    add     x4, x4, #1
    subs    x1, x1, #2
    b.ne    .Ldecode_loop

.Ldecode_done:
    mov     x0, x4
    ret

.Ldecode_error:
    mov     x0, #-1
    ret

    .size   hex_decode, . - hex_decode

    .section .rodata
.Lhex_table:
    .ascii  "0123456789abcdef"
