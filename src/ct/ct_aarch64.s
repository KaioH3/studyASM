// Constant-time crypto primitives — AArch64 (GAS, AAPCS64)
// No branches on secret data, no data-dependent memory access.

    .text

// uint64_t ct_select_u64(uint64_t a, uint64_t b, uint64_t flag)
//   x0 = a, x1 = b, x2 = flag
    .global ct_select_u64
    .type   ct_select_u64, %function
ct_select_u64:
    cmp     x2, #0
    csel    x0, x0, x1, eq      // x0 = a if flag==0, b if flag!=0
    ret
    .size   ct_select_u64, . - ct_select_u64

// uint64_t ct_is_zero(uint64_t x)
//   x0 = x
    .global ct_is_zero
    .type   ct_is_zero, %function
ct_is_zero:
    cmp     x0, #0
    cset    x0, eq              // x0 = 1 if x==0, 0 otherwise
    ret
    .size   ct_is_zero, . - ct_is_zero

// uint64_t ct_eq(const uint8_t *a, const uint8_t *b, size_t len)
//   x0 = a, x1 = b, x2 = len
    .global ct_eq
    .type   ct_eq, %function
ct_eq:
    mov     w3, #0              // accumulator = 0
    cbz     x2, .Leq_done

.Leq_loop:
    ldrb    w4, [x0], #1        // a[i]
    ldrb    w5, [x1], #1        // b[i]
    eor     w4, w4, w5          // diff
    orr     w3, w3, w4          // accumulate
    subs    x2, x2, #1
    b.ne    .Leq_loop

.Leq_done:
    cmp     w3, #0
    cset    x0, eq              // 1 if all matched, 0 otherwise
    ret
    .size   ct_eq, . - ct_eq

// void ct_select_buf(uint8_t *out, const uint8_t *a, const uint8_t *b,
//                    size_t len, uint64_t flag)
//   x0 = out, x1 = a, x2 = b, x3 = len, x4 = flag
    .global ct_select_buf
    .type   ct_select_buf, %function
ct_select_buf:
    // Build mask: flag==0 → mask=0x00, flag!=0 → mask=0xFF
    neg     x5, x4              // borrow if nonzero
    asr     x5, x5, #63        // sign extend: 0 or 0xFFFFFFFF_FFFFFFFF
    cbz     x3, .Lselbuf_done

.Lselbuf_loop:
    ldrb    w6, [x1], #1        // a[i]
    ldrb    w7, [x2], #1        // b[i]
    eor     w8, w6, w7          // a ^ b
    and     w8, w8, w5          // (a ^ b) & mask
    eor     w8, w8, w6          // result: a or b
    strb    w8, [x0], #1
    subs    x3, x3, #1
    b.ne    .Lselbuf_loop

.Lselbuf_done:
    ret
    .size   ct_select_buf, . - ct_select_buf

// void ct_lookup(uint8_t *out, const uint8_t *table, size_t index,
//                size_t n_entries, size_t entry_size)
//   x0 = out, x1 = table, x2 = index, x3 = n_entries, x4 = entry_size
    .global ct_lookup
    .type   ct_lookup, %function
ct_lookup:
    stp     x19, x20, [sp, #-48]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]

    mov     x19, x0             // out
    mov     x20, x1             // table
    mov     x21, x2             // target index
    mov     x22, x4             // entry_size

    // Zero output buffer
    mov     x5, x19
    mov     x6, x22
.Llookup_zero:
    cbz     x6, .Llookup_scan
    strb    wzr, [x5], #1
    subs    x6, x6, #1
    b.ne    .Llookup_zero

.Llookup_scan:
    mov     x23, #0             // i = 0
    mov     x24, x20            // current entry ptr

.Llookup_entry:
    cmp     x23, x3
    b.eq    .Llookup_done

    // mask = (i == index) ? 0xFF : 0x00
    cmp     x23, x21
    cset    w5, eq
    neg     w5, w5              // 0 or 0xFFFFFFFF

    // Copy with mask
    mov     x6, #0              // j = 0
.Llookup_byte:
    cmp     x6, x22
    b.eq    .Llookup_next
    ldrb    w7, [x24, x6]       // entry[j]
    and     w7, w7, w5          // masked
    ldrb    w8, [x19, x6]       // out[j]
    orr     w8, w8, w7          // out[j] |= masked
    strb    w8, [x19, x6]
    add     x6, x6, #1
    b       .Llookup_byte

.Llookup_next:
    add     x24, x24, x22      // next entry
    add     x23, x23, #1       // i++
    b       .Llookup_entry

.Llookup_done:
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp], #48
    ret
    .size   ct_lookup, . - ct_lookup

// uint64_t ct_is_negative(int64_t x)
//   x0 = x (signed)
    .global ct_is_negative
    .type   ct_is_negative, %function
ct_is_negative:
    lsr     x0, x0, #63        // sign bit → bit 0
    ret
    .size   ct_is_negative, . - ct_is_negative
