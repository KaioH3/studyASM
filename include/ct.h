#ifndef CT_H
#define CT_H

#include <stdint.h>
#include <stddef.h>

/* Constant-time select: returns a if flag==0, b if flag==1. No branch. */
uint64_t ct_select_u64(uint64_t a, uint64_t b, uint64_t flag);

/* Constant-time zero test: returns 1 if x==0, 0 otherwise. No branch. */
uint64_t ct_is_zero(uint64_t x);

/* Constant-time equality: returns 1 if a[0..len-1]==b[0..len-1]. No early exit. */
uint64_t ct_eq(const uint8_t *a, const uint8_t *b, size_t len);

/* Constant-time buffer select: copies a or b to out based on flag. No branch. */
void ct_select_buf(uint8_t *out, const uint8_t *a, const uint8_t *b,
                   size_t len, uint64_t flag);

/* Constant-time table lookup: reads entry at index without cache timing leak. */
void ct_lookup(uint8_t *out, const uint8_t *table, size_t index,
               size_t n_entries, size_t entry_size);

/* Constant-time sign test: returns 1 if x < 0 (signed), 0 otherwise. No branch. */
uint64_t ct_is_negative(int64_t x);

#endif
