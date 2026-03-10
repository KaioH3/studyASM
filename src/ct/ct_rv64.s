# Constant-time crypto primitives — RISC-V 64 (GAS)
# No branches on secret data, no data-dependent memory access.

    .text

# uint64_t ct_select_u64(uint64_t a, uint64_t b, uint64_t flag)
#   a0 = a, a1 = b, a2 = flag
    .global ct_select_u64
    .type   ct_select_u64, @function
ct_select_u64:
    # mask = (flag != 0) ? ~0 : 0
    snez    t0, a2              # t0 = (flag != 0) ? 1 : 0
    neg     t0, t0              # t0 = 0 or 0xFFFFFFFF_FFFFFFFF
    # result = (a & ~mask) | (b & mask) = a ^ ((a ^ b) & mask)
    xor     t1, a0, a1          # t1 = a ^ b
    and     t1, t1, t0          # t1 = (a ^ b) & mask
    xor     a0, a0, t1          # a0 = a ^ ((a ^ b) & mask)
    ret
    .size   ct_select_u64, . - ct_select_u64

# uint64_t ct_is_zero(uint64_t x)
#   a0 = x
    .global ct_is_zero
    .type   ct_is_zero, @function
ct_is_zero:
    seqz    a0, a0              # a0 = (x == 0) ? 1 : 0
    ret
    .size   ct_is_zero, . - ct_is_zero

# uint64_t ct_eq(const uint8_t *a, const uint8_t *b, size_t len)
#   a0 = a, a1 = b, a2 = len
    .global ct_eq
    .type   ct_eq, @function
ct_eq:
    li      t0, 0               # accumulator = 0
    beqz    a2, .Leq_done

.Leq_loop:
    lbu     t1, 0(a0)           # a[i]
    lbu     t2, 0(a1)           # b[i]
    xor     t1, t1, t2          # diff
    or      t0, t0, t1          # accumulate
    addi    a0, a0, 1
    addi    a1, a1, 1
    addi    a2, a2, -1
    bnez    a2, .Leq_loop

.Leq_done:
    seqz    a0, t0              # 1 if all matched, 0 otherwise
    ret
    .size   ct_eq, . - ct_eq

# void ct_select_buf(uint8_t *out, const uint8_t *a, const uint8_t *b,
#                    size_t len, uint64_t flag)
#   a0 = out, a1 = a, a2 = b, a3 = len, a4 = flag
    .global ct_select_buf
    .type   ct_select_buf, @function
ct_select_buf:
    # mask = (flag != 0) ? ~0 : 0
    snez    t0, a4
    neg     t0, t0              # mask
    beqz    a3, .Lselbuf_done

.Lselbuf_loop:
    lbu     t1, 0(a1)           # a[i]
    lbu     t2, 0(a2)           # b[i]
    xor     t3, t1, t2          # a ^ b
    and     t3, t3, t0          # (a ^ b) & mask
    xor     t3, t3, t1          # result
    sb      t3, 0(a0)
    addi    a0, a0, 1
    addi    a1, a1, 1
    addi    a2, a2, 1
    addi    a3, a3, -1
    bnez    a3, .Lselbuf_loop

.Lselbuf_done:
    ret
    .size   ct_select_buf, . - ct_select_buf

# void ct_lookup(uint8_t *out, const uint8_t *table, size_t index,
#                size_t n_entries, size_t entry_size)
#   a0 = out, a1 = table, a2 = index, a3 = n_entries, a4 = entry_size
    .global ct_lookup
    .type   ct_lookup, @function
ct_lookup:
    addi    sp, sp, -48
    sd      s0, 0(sp)
    sd      s1, 8(sp)
    sd      s2, 16(sp)
    sd      s3, 24(sp)
    sd      s4, 32(sp)
    sd      s5, 40(sp)

    mv      s0, a0              # out
    mv      s1, a1              # table
    mv      s2, a2              # target index
    mv      s3, a4              # entry_size

    # Zero output buffer
    mv      t0, s0
    mv      t1, s3
.Llookup_zero:
    beqz    t1, .Llookup_scan
    sb      zero, 0(t0)
    addi    t0, t0, 1
    addi    t1, t1, -1
    j       .Llookup_zero

.Llookup_scan:
    li      s4, 0               # i = 0
    mv      s5, s1              # current entry ptr

.Llookup_entry:
    beq     s4, a3, .Llookup_done

    # mask = (i == index) ? 0xFF : 0x00
    xor     t0, s4, s2          # i ^ index
    seqz    t0, t0              # 1 if equal
    neg     t0, t0              # 0 or ~0

    # Copy with mask
    li      t1, 0               # j = 0
.Llookup_byte:
    beq     t1, s3, .Llookup_next
    add     t2, s5, t1          # &entry[j]
    lbu     t3, 0(t2)           # entry[j]
    and     t3, t3, t0          # masked
    add     t4, s0, t1          # &out[j]
    lbu     t5, 0(t4)           # out[j]
    or      t5, t5, t3          # out[j] |= masked
    sb      t5, 0(t4)
    addi    t1, t1, 1
    j       .Llookup_byte

.Llookup_next:
    add     s5, s5, s3          # next entry
    addi    s4, s4, 1           # i++
    j       .Llookup_entry

.Llookup_done:
    ld      s0, 0(sp)
    ld      s1, 8(sp)
    ld      s2, 16(sp)
    ld      s3, 24(sp)
    ld      s4, 32(sp)
    ld      s5, 40(sp)
    addi    sp, sp, 48
    ret
    .size   ct_lookup, . - ct_lookup

# uint64_t ct_is_negative(int64_t x)
#   a0 = x (signed)
    .global ct_is_negative
    .type   ct_is_negative, @function
ct_is_negative:
    srli    a0, a0, 63          # sign bit → bit 0
    ret
    .size   ct_is_negative, . - ct_is_negative
