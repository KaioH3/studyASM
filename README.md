# studyASM

Multi-architecture assembly toolkit — every algorithm written natively in **x86_64**, **AArch64**, and **RISC-V 64**.

528 tests passing across 3 architectures.

## What's inside

### Cryptography (hardware-accelerated)
- **AES-128** — AES-NI (Intel), ARMv8 Crypto Extensions, software fallback (RISC-V)
- **SHA-256** — SHA-NI (Intel), ARMv8 SHA2, software fallback (RISC-V)
- Tested against NIST official vectors

### ML / AI Inference Primitives
- **Dot product INT8** — core operation for quantized neural networks
- **INT8 matrix multiply (GEMM)** — the heaviest operation in AI inference
- **ReLU activation** — same primitives used internally by llama.cpp and ggml

### Constant-Time Cryptography
6 primitives that execute in constant time regardless of input, protecting against timing attacks:
- `ct_select_u64` — branchless conditional select
- `ct_is_zero` — branchless zero test
- `ct_eq` — constant-time buffer comparison (no early exit)
- `ct_select_buf` — branchless buffer select
- `ct_lookup` — cache-timing-safe table lookup
- `ct_is_negative` — branchless sign test

### SIMD Optimizations
- **SSE2 / SSSE3 / SSE4.2** (128-bit) — x86_64
- **AVX2** (256-bit) — x86_64
- **NEON** — AArch64

### CPU Feature Detection
Runtime detection via CPUID (Intel) / MRS (ARM) — enables auto-dispatch to hardware-accelerated paths when available.

### Base Algorithms
FNV-1a hash, XOR cipher, Hex encode/decode, Base64 encode/decode, CRC-32

## Numbers

| Metric | Count |
|---|---|
| Assembly files | 44 |
| Modules | 10 |
| Architectures | 3 (x86_64, AArch64, RISC-V 64) |
| Tests | 528 (176 per architecture) |
| CLI commands | 16 |
| C API headers | 5 |
| Benchmarks | 3 |

## Project Structure

```
src/
├── aes/            AES-128 encrypt/decrypt + key expansion
├── sha256/         SHA-256 block transform
├── ml/             Dot product, GEMM, ReLU (INT8)
├── ct/             Constant-time primitives
├── cpudetect/      Runtime CPU feature detection
├── fnv1a/          FNV-1a hash
├── hex/            Hex encode/decode (scalar + SIMD + AVX2)
├── base64/         Base64 encode/decode
├── crc32/          CRC-32 (scalar + SIMD)
├── xor_cipher/     XOR cipher
├── main.c          CLI entry point
├── bench.c         Scalar + SIMD benchmarks
├── bench_ct.c      Constant-time timing analysis
└── bench_ml.c      ML primitives benchmarks
include/
├── toolkit.h       Base algorithms API
├── crypto_hw.h     AES + SHA-256 API
├── ct.h            Constant-time API
├── ml.h            ML primitives API
└── cpudetect.h     CPU detection API
tests/
├── test_runner.c   Base algorithm tests
├── test_crypto_hw.c AES + SHA-256 tests (NIST vectors)
├── test_ct.c       Constant-time tests
├── test_ml.c       ML primitives tests
└── test_cpudetect.c CPU detection tests
```

## Building

### Prerequisites

- **x86_64 (native):** GCC, NASM
- **AArch64 (cross):** `aarch64-linux-gnu-gcc`, `aarch64-linux-gnu-as`, QEMU user
- **RISC-V 64 (cross):** `riscv64-linux-gnu-gcc`, `riscv64-linux-gnu-as`, QEMU user

```bash
# Install cross-compilation toolchains (Ubuntu/Debian)
sudo apt install gcc-aarch64-linux-gnu gcc-riscv64-linux-gnu \
                 qemu-user nasm
```

### Build & Test

```bash
# Build for host architecture
make

# Build for a specific architecture
make ARCH=aarch64
make ARCH=rv64

# Run tests (uses QEMU for cross-compiled targets)
make test

# Run tests for ALL architectures
make test-all

# Benchmarks
make bench       # Scalar + SIMD
make bench-ct    # Constant-time timing analysis
make bench-ml    # ML primitives
```

## CLI Usage

```bash
./build/x86_64/toolkit <command> [args...]

# Hashing
./build/x86_64/toolkit fnv1a "hello world"
./build/x86_64/toolkit sha256 "hello"
./build/x86_64/toolkit crc32 "test data"

# Encoding
./build/x86_64/toolkit hex-encode "hello"
./build/x86_64/toolkit hex-decode "68656c6c6f"
./build/x86_64/toolkit base64-encode "hello"
./build/x86_64/toolkit base64-decode "aGVsbG8="

# Encryption
./build/x86_64/toolkit xor "secret" "key"
./build/x86_64/toolkit aes-encrypt 00112233445566778899aabbccddeeff 000102030405060708090a0b0c0d0e0f
./build/x86_64/toolkit aes-decrypt 69c4e0d86a7b0430d8cdb78070b4c55a 000102030405060708090a0b0c0d0e0f

# Constant-time ops
./build/x86_64/toolkit ct-select 42 99 1
./build/x86_64/toolkit ct-is-zero 0
./build/x86_64/toolkit ct-eq "abc" "abc"

# CPU detection
./build/x86_64/toolkit cpu-info
```

## Architecture Notes

Each algorithm has three implementations:

| File suffix | Architecture | Assembler | ISA extensions |
|---|---|---|---|
| `*_x86_64.asm` | x86_64 | NASM (Intel syntax) | SSE2, SSSE3, SSE4.2, AVX2, AES-NI, SHA-NI |
| `*_aarch64.s` | AArch64 | GAS (AT&T syntax) | NEON, ARMv8 Crypto, ARMv8 SHA2 |
| `*_rv64.s` | RISC-V 64 | GAS | RV64I base (software implementations) |

Cross-compiled targets link statically and run under QEMU user-mode emulation for testing.

## License

MIT
