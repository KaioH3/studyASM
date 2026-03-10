# Crypto/Hash Multi-CPU Assembly Toolkit
# Usage:
#   make                — build for host architecture
#   make ARCH=aarch64   — cross-compile for ARM64
#   make ARCH=rv64      — cross-compile for RISC-V 64
#   make test           — run tests (QEMU if cross)
#   make test-all       — test all architectures
#   make test-summary   — test all architectures, print totals per arch
#   make bench          — run benchmarks (scalar + SIMD)
#   make bench-ct       — run constant-time benchmarks + timing analysis
#   make bench-ml       — run ML primitives benchmarks
#   make test-ct        — run constant-time primitives tests
#   make clean          — remove build artifacts

# Auto-detect host architecture
HOST_ARCH := $(shell uname -m)
ifeq ($(HOST_ARCH),x86_64)
  HOST_ARCH := x86_64
else ifeq ($(HOST_ARCH),aarch64)
  HOST_ARCH := aarch64
else ifneq (,$(findstring riscv64,$(HOST_ARCH)))
  HOST_ARCH := rv64
endif

ARCH ?= $(HOST_ARCH)

# Directories
SRCDIR   := src
BUILDDIR := build/$(ARCH)
INCDIR   := include
TESTDIR  := tests

# Auto-discover algorithm directories
ALGOS := $(notdir $(patsubst %/,%,$(wildcard $(SRCDIR)/*/)))

# Toolchain configuration per architecture
ifeq ($(ARCH),x86_64)
  CC       := gcc
  AS       := nasm
  LD       := gcc
  ASFLAGS  := -f elf64 -g -F dwarf
  CFLAGS   := -Wall -Wextra -O2 -g -I$(INCDIR)
  LDFLAGS  :=
  ASM_EXT  := .asm
  QEMU     :=
else ifeq ($(ARCH),aarch64)
  CC       := aarch64-linux-gnu-gcc
  AS       := aarch64-linux-gnu-as
  LD       := aarch64-linux-gnu-gcc
  ASFLAGS  := -g -march=armv8-a+crypto+sha2
  CFLAGS   := -Wall -Wextra -O2 -g -I$(INCDIR)
  LDFLAGS  := -static
  ASM_EXT  := .s
  QEMU     := qemu-aarch64
else ifeq ($(ARCH),rv64)
  CC       := riscv64-linux-gnu-gcc
  AS       := riscv64-linux-gnu-as
  LD       := riscv64-linux-gnu-gcc
  ASFLAGS  := -g
  CFLAGS   := -Wall -Wextra -O2 -g -I$(INCDIR)
  LDFLAGS  := -static
  ASM_EXT  := .s
  QEMU     := qemu-riscv64
else
  $(error Unsupported ARCH=$(ARCH). Use x86_64, aarch64, or rv64)
endif

# Collect assembly source files for the target architecture
# Base (scalar) sources — exclude SIMD and AVX2 variants
ASM_SRCS :=
SIMD_SRCS :=
AVX2_SRCS :=
ifeq ($(ARCH),x86_64)
  ASM_SRCS  := $(filter-out %_simd.asm %_avx2.asm,$(wildcard $(SRCDIR)/*/*_x86_64.asm))
  SIMD_SRCS := $(wildcard $(SRCDIR)/*/*_x86_64_simd.asm)
  AVX2_SRCS := $(wildcard $(SRCDIR)/*/*_x86_64_avx2.asm)
else ifeq ($(ARCH),aarch64)
  ASM_SRCS  := $(filter-out %_simd.s,$(wildcard $(SRCDIR)/*/*_aarch64.s))
  SIMD_SRCS := $(wildcard $(SRCDIR)/*/*_aarch64_simd.s)
  # No AVX2 for AArch64
else ifeq ($(ARCH),rv64)
  ASM_SRCS  := $(wildcard $(SRCDIR)/*/*_rv64.s)
  # No SIMD or AVX2 for RISC-V
endif

# Object files from assembly
ASM_OBJS  := $(patsubst $(SRCDIR)/%,$(BUILDDIR)/%.o,$(ASM_SRCS))
SIMD_OBJS := $(patsubst $(SRCDIR)/%,$(BUILDDIR)/%.o,$(SIMD_SRCS))
AVX2_OBJS := $(patsubst $(SRCDIR)/%,$(BUILDDIR)/%.o,$(AVX2_SRCS))
ALL_ASM_OBJS := $(ASM_OBJS) $(SIMD_OBJS) $(AVX2_OBJS)

# C source files
MAIN_SRC     := $(SRCDIR)/main.c
MAIN_OBJ     := $(BUILDDIR)/main.o
TEST_RUNNER  := $(TESTDIR)/test_runner.c
TEST_CT_SRC  := $(TESTDIR)/test_ct.c
TEST_CRYPTO_SRC := $(TESTDIR)/test_crypto_hw.c
TEST_ML_SRC  := $(TESTDIR)/test_ml.c
TEST_CPUDETECT_SRC := $(TESTDIR)/test_cpudetect.c
TEST_SRCS    := $(filter-out $(TEST_RUNNER) $(TEST_CT_SRC) $(TEST_CRYPTO_SRC) $(TEST_ML_SRC) $(TEST_CPUDETECT_SRC),$(wildcard $(TESTDIR)/test_*.c))
TEST_OBJS    := $(patsubst $(TESTDIR)/%,$(BUILDDIR)/tests/%.o,$(TEST_SRCS))
RUNNER_OBJ   := $(BUILDDIR)/tests/test_runner.o
TEST_CT_OBJ  := $(BUILDDIR)/tests/test_ct.o
TEST_CRYPTO_OBJ := $(BUILDDIR)/tests/test_crypto_hw.o
TEST_ML_OBJ  := $(BUILDDIR)/tests/test_ml.o
TEST_CPUDETECT_OBJ := $(BUILDDIR)/tests/test_cpudetect.o

# Bench
BENCH_SRC    := $(SRCDIR)/bench.c
BENCH_OBJ    := $(BUILDDIR)/bench.o
BENCH_BIN    := $(BUILDDIR)/bench_toolkit

# Bench CT
BENCH_CT_SRC := $(SRCDIR)/bench_ct.c
BENCH_CT_OBJ := $(BUILDDIR)/bench_ct.o
BENCH_CT_BIN := $(BUILDDIR)/bench_ct

# Bench ML
BENCH_ML_SRC := $(SRCDIR)/bench_ml.c
BENCH_ML_OBJ := $(BUILDDIR)/bench_ml.o
BENCH_ML_BIN := $(BUILDDIR)/bench_ml

# Targets
TOOLKIT_BIN := $(BUILDDIR)/toolkit
TEST_BIN    := $(BUILDDIR)/test_toolkit
TEST_CT_BIN := $(BUILDDIR)/test_ct
TEST_CRYPTO_BIN := $(BUILDDIR)/test_crypto_hw
TEST_ML_BIN := $(BUILDDIR)/test_ml
TEST_CPUDETECT_BIN := $(BUILDDIR)/test_cpudetect

# Demo
DEMO_SRC    := examples/demo.c
DEMO_OBJ    := $(BUILDDIR)/demo.o
DEMO_BIN    := $(BUILDDIR)/demo

.PHONY: all test test-ct test-all test-summary bench bench-ct bench-ml demo clean

all: $(TOOLKIT_BIN)

# Link main binary
$(TOOLKIT_BIN): $(MAIN_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^

# Link test binary (original tests — no ct, crypto, ml, cpudetect)
$(TEST_BIN): $(RUNNER_OBJ) $(TEST_OBJS) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^

# Link CT test binary
$(TEST_CT_BIN): $(TEST_CT_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^

# Link crypto HW test binary
$(TEST_CRYPTO_BIN): $(TEST_CRYPTO_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^

# Link ML test binary
$(TEST_ML_BIN): $(TEST_ML_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^ -lm

# Link cpudetect test binary
$(TEST_CPUDETECT_BIN): $(TEST_CPUDETECT_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^

# Compile C sources
$(BUILDDIR)/%.o: $(SRCDIR)/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c -o $@ $<

$(BUILDDIR)/tests/%.o: $(TESTDIR)/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c -o $@ $<

# Assemble NASM (x86_64) — base
$(BUILDDIR)/%.asm.o: $(SRCDIR)/%.asm
	@mkdir -p $(dir $@)
	$(AS) $(ASFLAGS) -o $@ $<

# Assemble GAS (aarch64, rv64)
$(BUILDDIR)/%.s.o: $(SRCDIR)/%.s
	@mkdir -p $(dir $@)
	$(AS) $(ASFLAGS) -o $@ $<

# Link benchmark binary
$(BENCH_BIN): $(BENCH_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^

# Link CT benchmark binary
$(BENCH_CT_BIN): $(BENCH_CT_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -lm -o $@ $^

# Link ML benchmark binary
$(BENCH_ML_BIN): $(BENCH_ML_OBJ) $(ALL_ASM_OBJS)
	@mkdir -p $(dir $@)
	$(LD) $(CFLAGS) $(LDFLAGS) -o $@ $^ -lm

# Run all tests
test: $(TEST_BIN) $(TEST_CT_BIN) $(TEST_CRYPTO_BIN) $(TEST_ML_BIN) $(TEST_CPUDETECT_BIN)
	$(QEMU) ./$(TEST_BIN)
	$(QEMU) ./$(TEST_CT_BIN)
	$(QEMU) ./$(TEST_CRYPTO_BIN)
	$(QEMU) ./$(TEST_ML_BIN)
	$(QEMU) ./$(TEST_CPUDETECT_BIN)

# Run CT tests only
test-ct: $(TEST_CT_BIN)
	$(QEMU) ./$(TEST_CT_BIN)

# Run benchmarks (includes SIMD + AVX2 columns)
bench: $(BENCH_BIN)
	$(QEMU) ./$(BENCH_BIN)

# Run CT benchmarks + timing analysis
bench-ct: $(BENCH_CT_BIN)
	$(QEMU) ./$(BENCH_CT_BIN)

# Run ML benchmarks
bench-ml: $(BENCH_ML_BIN)
	$(QEMU) ./$(BENCH_ML_BIN)

# Test all architectures
test-all:
	@echo "=== Testing x86_64 ==="
	$(MAKE) test ARCH=x86_64
	@echo "=== Testing aarch64 ==="
	$(MAKE) test ARCH=aarch64
	@echo "=== Testing rv64 ==="
	$(MAKE) test ARCH=rv64

# Test all architectures and print a clean per-arch summary
test-summary:
	@echo ""
	@echo "  studyASM · test summary"
	@echo "  ──────────────────────────────────────────────────"
	@grand_pass=0; grand_total=0; \
	for arch in x86_64 aarch64 rv64; do \
		out=$$($(MAKE) test ARCH=$$arch 2>/dev/null); \
		p=$$(echo "$$out" | awk '/Results:/ {split($$3,a,"/"); pass+=a[1]} END {print pass+0}'); \
		t=$$(echo "$$out" | awk '/Results:/ {split($$3,a,"/"); tot+=a[2]}  END {print tot+0}'); \
		if [ "$$arch" = "x86_64"  ]; then note="(native)          "; fi; \
		if [ "$$arch" = "aarch64" ]; then note="(via qemu-aarch64)"; fi; \
		if [ "$$arch" = "rv64"    ]; then note="(via qemu-riscv64)"; fi; \
		printf "  %-10s  %3d/%-3d passed  %s\n" "$$arch" "$$p" "$$t" "$$note"; \
		grand_pass=$$((grand_pass + p)); \
		grand_total=$$((grand_total + t)); \
	done; \
	echo "  ──────────────────────────────────────────────────"; \
	printf "  %-10s  %3d/%-3d passed\n" "TOTAL" "$$grand_pass" "$$grand_total"
	@echo ""

clean:
	rm -rf build/
