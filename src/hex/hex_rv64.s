# Hex encode/decode — RISC-V 64 (GAS)
#
# size_t  hex_encode(const uint8_t *data, size_t len, char *out)
#   a0 = data, a1 = len, a2 = out → returns output length in a0
#
# ssize_t hex_decode(const char *hex, size_t len, uint8_t *out)
#   a0 = hex, a1 = len, a2 = out → returns bytes written or -1

    .text

# ===== hex_encode =====
    .global hex_encode
    .type   hex_encode, @function

hex_encode:
    mv      t0, a2                  # t0 = out pointer
    li      t1, 0                   # output count
    beqz    a1, .Lencode_done

    la      t2, .Lhex_table

.Lencode_loop:
    lbu     t3, 0(a0)              # input byte
    srli    t4, t3, 4              # high nibble
    andi    t3, t3, 0x0f           # low nibble

    add     t5, t2, t4
    lbu     t4, 0(t5)              # hex char for high
    sb      t4, 0(t0)

    add     t5, t2, t3
    lbu     t3, 0(t5)              # hex char for low
    sb      t3, 1(t0)

    addi    t0, t0, 2
    addi    t1, t1, 2
    addi    a0, a0, 1
    addi    a1, a1, -1
    bnez    a1, .Lencode_loop

.Lencode_done:
    mv      a0, t1
    ret

    .size   hex_encode, . - hex_encode

# ===== hex_decode =====
    .global hex_decode
    .type   hex_decode, @function

hex_decode:
    # Check odd length
    andi    t0, a1, 1
    bnez    t0, .Ldecode_error

    mv      t0, a2                  # t0 = out pointer
    li      t1, 0                   # output count
    beqz    a1, .Ldecode_done

.Ldecode_loop:
    lbu     t2, 0(a0)              # high hex char
    # Convert hex char t2 → t2 value
    li      t3, '0'
    blt     t2, t3, .Ldecode_error
    li      t3, '9'
    ble     t2, t3, .Lhigh_09
    li      t3, 'a'
    blt     t2, t3, .Lhigh_try_upper
    li      t3, 'f'
    ble     t2, t3, .Lhigh_af
    j       .Ldecode_error

.Lhigh_try_upper:
    li      t3, 'A'
    blt     t2, t3, .Ldecode_error
    li      t3, 'F'
    bgt     t2, t3, .Ldecode_error
    addi    t2, t2, -'A' + 10
    j       .Lhigh_done
.Lhigh_09:
    addi    t2, t2, -'0'
    j       .Lhigh_done
.Lhigh_af:
    addi    t2, t2, -'a' + 10

.Lhigh_done:
    slli    t4, t2, 4              # high nibble << 4

    lbu     t2, 1(a0)              # low hex char
    li      t3, '0'
    blt     t2, t3, .Ldecode_error
    li      t3, '9'
    ble     t2, t3, .Llow_09
    li      t3, 'a'
    blt     t2, t3, .Llow_try_upper
    li      t3, 'f'
    ble     t2, t3, .Llow_af
    j       .Ldecode_error

.Llow_try_upper:
    li      t3, 'A'
    blt     t2, t3, .Ldecode_error
    li      t3, 'F'
    bgt     t2, t3, .Ldecode_error
    addi    t2, t2, -'A' + 10
    j       .Llow_done
.Llow_09:
    addi    t2, t2, -'0'
    j       .Llow_done
.Llow_af:
    addi    t2, t2, -'a' + 10

.Llow_done:
    or      t4, t4, t2             # combine nibbles
    sb      t4, 0(t0)              # store byte
    addi    t0, t0, 1
    addi    t1, t1, 1
    addi    a0, a0, 2
    addi    a1, a1, -2
    bnez    a1, .Ldecode_loop

.Ldecode_done:
    mv      a0, t1
    ret

.Ldecode_error:
    li      a0, -1
    ret

    .size   hex_decode, . - hex_decode

    .section .rodata
.Lhex_table:
    .ascii  "0123456789abcdef"
