#ifndef CPUDETECT_H
#define CPUDETECT_H

#include <stdint.h>
#include <stdio.h>

/* Runtime CPU feature detection */
uint32_t cpu_has_sse42(void);
uint32_t cpu_has_avx2(void);
uint32_t cpu_has_aesni(void);
uint32_t cpu_has_sha(void);
uint32_t cpu_has_vnni(void);

/* Print all detected features to stdout */
static inline void cpu_print_features(void) {
    printf("CPU Features:\n");
    printf("  SSE4.2:    %s\n", cpu_has_sse42() ? "yes" : "no");
    printf("  AVX2:      %s\n", cpu_has_avx2()  ? "yes" : "no");
    printf("  AES-NI:    %s\n", cpu_has_aesni() ? "yes" : "no");
    printf("  SHA-NI:    %s\n", cpu_has_sha()   ? "yes" : "no");
    printf("  AVX-VNNI:  %s\n", cpu_has_vnni()  ? "yes" : "no");
}

#endif
