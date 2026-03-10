# studyASM

**ML inference and cryptography — in pure assembly, across 3 architectures.**

> The same math that powers ChatGPT, LLaMA, and BERT — sigmoid, softmax, GELU, matrix multiply — written by hand in x86_64, AArch64, and RISC-V 64 assembly. No frameworks. No compiler. Just registers and instructions.

[![ASM](https://img.shields.io/badge/ASM-NASM%20%7C%20GAS-red)]()
[![Architectures](https://img.shields.io/badge/arch-x86__64%20%7C%20AArch64%20%7C%20RISC--V%2064-333)]()
[![Tests](https://img.shields.io/badge/tests-780%20passed-brightgreen)]()
[![License](https://img.shields.io/badge/license-MIT-blue)]()

---

## What is this?

When you talk to ChatGPT or run LLaMA on your laptop, the AI is really just doing math — dot products, matrix multiplications, activation functions like ReLU and sigmoid. Libraries like PyTorch and llama.cpp run these operations using optimized low-level code.

**This project implements those same operations at the lowest level possible: hand-written assembly.** Each function is written three times — once for Intel/AMD (x86_64), once for ARM (AArch64), and once for RISC-V — using architecture-specific optimizations like AVX2, NEON, and FMA instructions.

It's not a toy. It's 61 assembly files, 780 tests across 3 architectures, real SIMD vectorization, and cryptographic functions validated against NIST official test vectors.

## Why does this matter?

- **Assembly = total hardware control.** No compiler deciding what instructions to use. You pick the registers, the SIMD width, the memory layout.
- **Same operations as production AI.** The `sigmoid_f32`, `softmax_f32`, and `gelu_f32` here do exactly what their counterparts in PyTorch/llama.cpp do — just with every instruction visible.
- **Real optimizations, not textbook examples.** FMA (fused multiply-add), reciprocal approximation with Newton-Raphson refinement, branchless programming, SIMD register reuse.
- **Educational but functional.** 780 tests prove these aren't just illustrations. They compute correct results on real hardware (and under QEMU emulation).

## Numbers

| Metric | Count |
|---|---|
| Assembly files | 61 |
| Modules | 10 |
| Architectures | 3 (x86_64, AArch64, RISC-V 64) |
| Tests | 780 (265 + 265 + 250) |
| ML functions | 9 (across 26 assembly files) |
| CLI commands | 15 |
| C API headers | 5 |
| Benchmarks | 3 (scalar+SIMD, constant-time, ML) |

## What's inside

### ML / AI Inference Primitives ⭐

The core of the project. Nine functions that cover the math behind modern neural network inference:

| Function | What it does | In plain English |
|---|---|---|
| `dot_i8` | INT8 dot product → INT32 | Multiply two lists of numbers and add them up (the building block of AI) |
| `relu_i8` | ReLU activation (in-place) | "If negative, make it zero" — the simplest activation function |
| `gemm_i8` | INT8 matrix multiply | The most expensive operation in AI — multiply entire matrices together |
| `gemm_i8_simd` | GEMM with AVX2/NEON | Same thing, but processing 8 (Intel) or 4 (ARM) columns at once |
| `sigmoid_f32` | Sigmoid activation | Squashes any number into the 0–1 range (used in attention layers) |
| `silu_f32` | SiLU/Swish activation | `x × sigmoid(x)` — used in LLaMA, Mistral, and modern LLMs |
| `gelu_f32` | GELU activation | Used in GPT, BERT, ViT — the default activation for transformers |
| `softmax_f32` | Softmax normalization | Turns a list of numbers into probabilities (every AI output uses this) |
| `layernorm_f32` | Layer normalization | Stabilizes training — every transformer layer starts with this |

**Optimizations applied:**
- **FMA3** (x86_64) / fused multiply-add (AArch64) — `a*b+c` in a single instruction instead of two
- **Reciprocal approximation + Newton-Raphson** — `vrcpps` (x86) / `frecpe+frecps` (ARM) for fast `1/x` without division
- **Branchless programming** — no `if` statements means no branch mispredictions
- **SIMD register reuse** — compute once, use across the whole vector
- **Pointer increment** — `add ptr, 16` instead of recalculating `base + i*4` every iteration

### Cryptography (hardware-accelerated)

- **AES-128** — AES-NI (Intel), ARMv8 Crypto Extensions, software fallback (RISC-V)
- **SHA-256** — SHA-NI (Intel), ARMv8 SHA2, software fallback (RISC-V)
- Validated against **NIST official test vectors**

### Constant-Time Cryptography

6 primitives that execute in the same number of cycles regardless of input — protecting against [timing attacks](https://en.wikipedia.org/wiki/Timing_attack):

| Primitive | Purpose |
|---|---|
| `ct_select_u64` | Pick A or B without branching |
| `ct_is_zero` | Test for zero without branching |
| `ct_eq` | Compare buffers without early exit |
| `ct_select_buf` | Pick buffer A or B without branching |
| `ct_lookup` | Table lookup safe from cache timing |
| `ct_is_negative` | Sign test without branching |

### Base Algorithms

FNV-1a hash, XOR cipher, Hex encode/decode (scalar + SSE + AVX2), Base64 encode/decode, CRC-32 (scalar + SIMD)

### CPU Feature Detection

Runtime detection via CPUID (Intel) / MRS (ARM) — auto-dispatches to hardware-accelerated code paths when available.

## Architectures

| File suffix | Architecture | Assembler | ISA extensions used |
|---|---|---|---|
| `*_x86_64.asm` | x86_64 | NASM (Intel syntax) | SSE2, SSSE3, SSE4.2, AVX2, FMA3, AES-NI, SHA-NI |
| `*_aarch64.s` | AArch64 | GAS | NEON, ARMv8 Crypto, ARMv8 SHA2, `frecpe`/`frecps` |
| `*_rv64.s` | RISC-V 64 | GAS | RV64I base (pure software — no vector extensions) |

Cross-compiled targets link statically and run under QEMU user-mode emulation for testing.

## Build & Test

### Prerequisites

```bash
# Ubuntu/Debian
sudo apt install gcc nasm \
  gcc-aarch64-linux-gnu gcc-riscv64-linux-gnu \
  qemu-user
```

### Commands

```bash
make                  # Build for host architecture
make ARCH=aarch64     # Cross-compile for ARM64
make ARCH=rv64        # Cross-compile for RISC-V 64

make test             # Run tests (QEMU if cross-compiled)
make test-all         # Test ALL 3 architectures

make bench            # Scalar + SIMD benchmarks
make bench-ct         # Constant-time timing analysis
make bench-ml         # ML primitives benchmarks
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
./build/x86_64/toolkit aes-encrypt <hex_plaintext> <hex_key>
./build/x86_64/toolkit aes-decrypt <hex_ciphertext> <hex_key>

# Constant-time operations
./build/x86_64/toolkit ct-select 42 99 1
./build/x86_64/toolkit ct-is-zero 0
./build/x86_64/toolkit ct-eq "abc" "abc"
./build/x86_64/toolkit ct-is-negative -5

# CPU detection
./build/x86_64/toolkit cpu-info
```

## Project Structure

```
src/
├── ml/             9 ML functions × 3 architectures (26 files)
│                   dot, relu, gemm, sigmoid, silu, gelu, softmax, layernorm
├── aes/            AES-128 encrypt/decrypt + key expansion
├── sha256/         SHA-256 block transform
├── ct/             Constant-time primitives (6 functions)
├── cpudetect/      Runtime CPU feature detection
├── hex/            Hex encode/decode (scalar + SIMD + AVX2)
├── crc32/          CRC-32 (scalar + SIMD)
├── base64/         Base64 encode/decode
├── fnv1a/          FNV-1a hash
├── xor_cipher/     XOR cipher (scalar + SIMD + AVX2)
├── main.c          CLI entry point (15 commands)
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
├── test_ml.c       ML primitives tests (182 cases)
└── test_cpudetect.c CPU detection tests
```

## License

MIT

---

---

# Documentação em Português

---

## O que é

Toolkit multi-arquitetura em assembly — as mesmas operações matemáticas que rodam dentro do ChatGPT, LLaMA e BERT, implementadas à mão em **x86_64**, **AArch64** e **RISC-V 64**.

61 arquivos assembly, 780 testes passando, 9 funções de inferência ML, criptografia com aceleração de hardware (AES-NI, SHA-NI), primitivas constant-time contra timing attacks, e otimizações SIMD reais (AVX2, FMA3, NEON).

## Por que importa?

- **Assembly = controle total sobre o hardware.** Sem compilador decidindo as instruções. Você escolhe os registradores, a largura SIMD, o layout de memória.
- **Mesmas operações da IA em produção.** O `sigmoid_f32`, `softmax_f32` e `gelu_f32` aqui fazem exatamente o que seus equivalentes no PyTorch/llama.cpp fazem — só que com cada instrução visível.
- **Otimizações reais.** FMA (fused multiply-add), aproximação recíproca com refinamento Newton-Raphson, programação branchless, reuso de registradores SIMD.
- **Educacional mas funcional.** 780 testes provam que não são apenas ilustrações.

## Funções ML

| Função | O que faz | Em português simples |
|---|---|---|
| `dot_i8` | Dot product INT8 → INT32 | Multiplica duas listas e soma tudo (o bloco básico da IA) |
| `relu_i8` | Ativação ReLU | "Se negativo, vira zero" |
| `gemm_i8` | Multiplicação de matrizes INT8 | A operação mais pesada da IA |
| `gemm_i8_simd` | GEMM com AVX2/NEON | Mesma coisa, processando 8 (Intel) ou 4 (ARM) colunas por vez |
| `sigmoid_f32` | Ativação sigmoid | Comprime qualquer número para 0–1 (usada em attention) |
| `silu_f32` | Ativação SiLU/Swish | `x × sigmoid(x)` — usada no LLaMA, Mistral |
| `gelu_f32` | Ativação GELU | Usada no GPT, BERT, ViT |
| `softmax_f32` | Normalização softmax | Transforma números em probabilidades |
| `layernorm_f32` | Layer normalization | Estabiliza o treinamento |

## Build e Testes

```bash
# Pré-requisitos (Ubuntu/Debian)
sudo apt install gcc nasm \
  gcc-aarch64-linux-gnu gcc-riscv64-linux-gnu \
  qemu-user

make                  # Compilar para arquitetura do host
make ARCH=aarch64     # Cross-compile ARM64
make ARCH=rv64        # Cross-compile RISC-V 64
make test-all         # Testar TODAS as 3 arquiteturas
```

## Licença

MIT
