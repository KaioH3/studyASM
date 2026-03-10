# Guia Pratico de Assembly Multi-Arquitetura

> Para programadores C que querem entender (e escrever) assembly de verdade.
> Baseado no projeto **studyASM** -- um toolkit criptografico/encoding real
> funcionando em x86_64, AArch64 e RISC-V 64.

---

## Indice

1. [Fundamentos](#1-fundamentos)
2. [Comparacao de ISA](#2-comparacao-de-isa)
3. [Armadilhas Classicas](#3-armadilhas-classicas)
4. [SIMD / NEON / AVX2](#4-simd--neon--avx2)
5. [Debugging Assembly](#5-debugging-assembly)
6. [Calling Conventions Deep Dive](#6-calling-conventions-deep-dive)
7. [Instrucoes Criptograficas](#7-instrucoes-criptograficas)
8. [ML/AI em Assembly](#8-mlai-em-assembly)
9. [Dicas para Trabalhar com Claude em Assembly](#9-dicas-para-trabalhar-com-claude-em-assembly)
10. [Referencia Rapida](#10-referencia-rapida)

---

## 1. Fundamentos

Se voce ja sabe C, assembly e "so" o que o compilador gera. A diferenca e que
voce controla tudo: registradores, stack, cada byte de memoria.

### 1.1 Registradores

Os registradores sao as variaveis locais do processador. Cada arquitetura tem
seu proprio conjunto.

#### x86_64 (Intel/AMD)

16 registradores de proposito geral (64 bits):

| Registrador | Proposito na System V ABI | Sub-registradores |
|-------------|---------------------------|-------------------|
| `rax`       | Retorno de funcao         | `eax`, `ax`, `al` |
| `rbx`       | Callee-saved              | `ebx`, `bx`, `bl` |
| `rcx`       | 4o argumento              | `ecx`, `cx`, `cl` |
| `rdx`       | 3o argumento              | `edx`, `dx`, `dl` |
| `rsi`       | 2o argumento              | `esi`, `si`, `sil`|
| `rdi`       | 1o argumento              | `edi`, `di`, `dil`|
| `rbp`       | Callee-saved (base ptr)   | `ebp`             |
| `rsp`       | Stack pointer             | `esp`             |
| `r8`-`r9`   | 5o-6o argumento           | `r8d`, `r8w`, `r8b`|
| `r10`-`r11` | Caller-saved (scratch)    | `r10d`...         |
| `r12`-`r15` | Callee-saved              | `r12d`...         |

Alem disso: `xmm0`-`xmm15` (SSE, 128 bits), `ymm0`-`ymm15` (AVX, 256 bits).

**Detalhe critico:** escrever em `eax` (32 bits) zera automaticamente os 32 bits
superiores de `rax`. Escrever em `ax` ou `al` NAO zera. Isso e proposital no
design x86_64 e evita dependencias falsas.

#### AArch64 (ARM64)

31 registradores de proposito geral + SP + ZR:

| Registrador | Proposito AAPCS64 | Forma 32-bit |
|-------------|-------------------|--------------|
| `x0`-`x7`  | Argumentos/retorno| `w0`-`w7`    |
| `x8`       | Indirect result    | `w8`         |
| `x9`-`x15` | Caller-saved       | `w9`-`w15`   |
| `x16`-`x17`| Intra-proc scratch | `w16`-`w17`  |
| `x18`      | Platform register  | `w18`        |
| `x19`-`x28`| Callee-saved       | `w19`-`w28`  |
| `x29`      | Frame pointer      | `w29`        |
| `x30`/`lr` | Link register      | `w30`        |
| `sp`       | Stack pointer       | -            |
| `xzr`/`wzr`| Zero register      | `wzr`        |

SIMD/FP: `v0`-`v31` (128 bits NEON), com alias `b0`/`h0`/`s0`/`d0`/`q0`.
Registradores `d8`-`d15` (low 64 bits de `v8`-`v15`) sao callee-saved.

**Detalhe critico:** `w0` e os 32 bits inferiores de `x0`. Quando voce escreve
em `w0`, os 32 bits superiores de `x0` sao zerados (igual a x86_64).
Mas usar `w0` como contador de loop pode destruir um ponteiro que estava em `x0`!
(Veja a [armadilha w0/x0](#34-aarch64-w0x0-aliasing)).

#### RISC-V 64

32 registradores de proposito geral (64 bits):

| Registrador | ABI Name | Proposito           |
|-------------|----------|---------------------|
| `x0`        | `zero`   | Sempre zero         |
| `x1`        | `ra`     | Return address      |
| `x2`        | `sp`     | Stack pointer       |
| `x3`        | `gp`     | Global pointer      |
| `x4`        | `tp`     | Thread pointer      |
| `x5`-`x7`   | `t0`-`t2`| Temporarios        |
| `x8`        | `s0`/`fp`| Callee-saved/frame  |
| `x9`        | `s1`     | Callee-saved        |
| `x10`-`x11` | `a0`-`a1`| Argumentos/retorno |
| `x12`-`x17` | `a2`-`a7`| Argumentos         |
| `x18`-`x27` | `s2`-`s11`| Callee-saved      |
| `x28`-`x31` | `t3`-`t6`| Temporarios        |

RISC-V NAO tem SIMD padrao no RV64I. A extensao V (vetorial) existe mas nao e
universal. Neste projeto, RISC-V usa implementacao escalar pura.

**Detalhe critico:** RISC-V e uma ISA de 64 bits, mas nao tem truncamento
automatico. Se voce faz operacoes de 32 bits (como SHA-256), precisa
explicitamente mascarar com `slli rd, rd, 32; srli rd, rd, 32` ou usar
instrucoes como `sext.w` e `lwu`.

### 1.2 A Stack

A stack cresce para baixo em todas as tres arquiteturas. O conceito e o mesmo
de C, mas voce gerencia manualmente.

**x86_64:**
```nasm
push    rbx             ; rsp -= 8, [rsp] = rbx
sub     rsp, 32         ; reserva 32 bytes
; ... usa [rsp], [rsp+8], etc.
add     rsp, 32
pop     rbx
```

**AArch64:** usa `stp`/`ldp` (store/load pair) -- mais eficiente:
```asm
stp     x19, x20, [sp, #-48]!   // sp -= 48, salva x19,x20 no topo
stp     x21, x22, [sp, #16]     // salva x21,x22 em sp+16
; ...
ldp     x21, x22, [sp, #16]
ldp     x19, x20, [sp], #48     // restaura e sp += 48
```

**RISC-V:** explicitamente ajusta sp e faz load/store:
```asm
addi    sp, sp, -48
sd      ra, 40(sp)
sd      s0, 32(sp)
; ...
ld      s0, 32(sp)
ld      ra, 40(sp)
addi    sp, sp, 48
```

> **Arquivo de referencia:** `src/sha256/sha256_rv64.s` -- prologo completo
> salvando 13 registradores (ra + s0-s11), stack frame de 368 bytes (256 para
> W array + 104 para registradores + 8 de alinhamento).

### 1.3 Sintaxe: Intel vs AT&T vs GAS ARM

O projeto usa tres assemblers:

| Arch    | Assembler | Sintaxe       | Extensao | Ordem dos operandos |
|---------|-----------|---------------|----------|---------------------|
| x86_64  | NASM      | Intel         | `.asm`   | `mov dst, src`      |
| AArch64 | GAS       | ARM unified   | `.s`     | `mov dst, src`      |
| RISC-V  | GAS       | RISC-V        | `.s`     | `op dst, src1, src2`|

NASM usa `section .text`, `section .rodata`, `global`, `%define`.
GAS usa `.text`, `.section .rodata`, `.global`, `.equ` / nao tem `#define` nativo.

---

## 2. Comparacao de ISA

### 2.1 Operacoes Basicas

A mesma operacao em C, nas tres arquiteturas:

| Operacao C          | x86_64 (NASM)            | AArch64 (GAS)           | RISC-V 64 (GAS)         |
|---------------------|--------------------------|-------------------------|--------------------------|
| `a = b`             | `mov rax, rbx`           | `mov x0, x1`            | `mv a0, a1`             |
| `a = 42`            | `mov rax, 42`            | `mov x0, #42`           | `li a0, 42`             |
| `a = *p`            | `mov rax, [rdi]`         | `ldr x0, [x0]`          | `ld a0, 0(a0)`          |
| `*p = a`            | `mov [rdi], rax`         | `str x0, [x1]`          | `sd a0, 0(a1)`          |
| `a += b`            | `add rax, rbx`           | `add x0, x0, x1`        | `add a0, a0, a1`        |
| `a -= b`            | `sub rax, rbx`           | `sub x0, x0, x1`        | `sub a0, a0, a1`        |
| `a &= b`            | `and rax, rbx`           | `and x0, x0, x1`        | `and a0, a0, a1`        |
| `a \|= b`           | `or rax, rbx`            | `orr x0, x0, x1`        | `or a0, a0, a1`         |
| `a ^= b`            | `xor rax, rbx`           | `eor x0, x0, x1`        | `xor a0, a0, a1`        |
| `a <<= n`           | `shl rax, n`             | `lsl x0, x0, #n`        | `slli a0, a0, n`        |
| `a >>= n` (logical) | `shr rax, n`             | `lsr x0, x0, #n`        | `srli a0, a0, n`        |
| `a >>= n` (arith.)  | `sar rax, n`             | `asr x0, x0, #n`        | `srai a0, a0, n`        |
| `a *= b`            | `imul rax, rbx`          | `mul x0, x0, x1`        | `mul a0, a0, a1`        |
| `if (a==b) goto L`  | `cmp rax,rbx; je L`      | `cmp x0,x1; b.eq L`     | `beq a0, a1, L`         |
| `if (a<b) goto L`   | `cmp rax,rbx; jl L`      | `cmp x0,x1; b.lt L`     | `blt a0, a1, L`         |
| `return`            | `ret`                    | `ret`                   | `ret` (alias `jalr zero,ra,0`) |
| Chamar funcao       | `call func`              | `bl func`               | `call func` (ou `jal ra,func`) |

### 2.2 Load/Store (tamanhos)

| C tipo       | x86_64              | AArch64            | RISC-V             |
|-------------|---------------------|--------------------|--------------------|
| `uint8_t`   | `movzx eax, byte[p]`| `ldrb w0, [x1]`   | `lbu t0, 0(a0)`   |
| `int8_t`    | `movsx eax, byte[p]`| `ldrsb w0, [x1]`  | `lb t0, 0(a0)`    |
| `uint16_t`  | `movzx eax, word[p]`| `ldrh w0, [x1]`   | `lhu t0, 0(a0)`   |
| `uint32_t`  | `mov eax, [p]`      | `ldr w0, [x1]`    | `lwu t0, 0(a0)`   |
| `int32_t`   | `mov eax, [p]`      | `ldr w0, [x1]`    | `lw t0, 0(a0)`    |
| `uint64_t`  | `mov rax, [p]`      | `ldr x0, [x1]`    | `ld t0, 0(a0)`    |

> **Atencao:** Em RISC-V, `lw` faz sign-extension para 64 bits! Se voce quer
> um uint32_t, DEVE usar `lwu`. Esse e um dos bugs mais comuns neste projeto
> (veja [Armadilha 3.1](#31-rv64-lw-vs-lwu-sign-extension)).

### 2.3 Modelo de Memoria: CISC vs RISC

x86_64 e CISC: pode operar diretamente na memoria.
```nasm
add     dword [rdi], 1      ; incrementa valor na memoria (read-modify-write)
xor     byte [rdi], al      ; XOR direto na memoria
```

AArch64 e RISC-V sao load/store: toda operacao e entre registradores.
```asm
; AArch64: incrementar valor na memoria
ldr     w0, [x1]
add     w0, w0, #1
str     w0, [x1]
```

Isso significa mais instrucoes em ARM/RISC-V, mas cada instrucao e simples
e previsivel -- melhor para pipelines modernos.

---

## 3. Armadilhas Classicas

Estes sao bugs reais encontrados durante o desenvolvimento deste projeto.
Cada um custou horas de debug.

### 3.1 RV64 `lw` vs `lwu` -- Sign Extension

**O bug:** A implementacao AES em RISC-V usava `lw` para carregar bytes
da S-box por indice. Quando o indice era >= 128 (ex: byte 0x80), o valor
era sign-extended para 0xFFFFFFFF_FFFFFF80, gerando um endereco de memoria
invalido ao somar com o ponteiro base da tabela.

**Causa raiz:** Em RISC-V 64, `lw` (Load Word) faz **sign-extension** do bit 31
para os bits 32-63. Para valores >= 0x80000000, isso preenche com 1s.
`lwu` (Load Word Unsigned) faz **zero-extension**.

**Exemplo concreto** (`src/aes/aes_rv64.s`):
```asm
# ERRADO -- lw faz sign-extension!
lw      t2, 0(t1)          # Se word = 0x80808080, t2 = 0xFFFFFFFF80808080

# CORRETO -- lwu faz zero-extension
lwu     t2, 0(t1)          # t2 = 0x0000000080808080
```

**O segfault:** O valor sign-extended era usado como indice para lookup na
S-box de 256 bytes. Um indice negativo (0xFFFF...FF80) apontava para
memoria nao mapeada.

**Regra:** Em RISC-V, SEMPRE use `lwu` quando o valor de 32 bits e unsigned
(indices, mascaras, contadores de hash). Use `lw` apenas quando voce realmente
quer o valor como signed int32.

> **Arquivo:** `src/aes/aes_rv64.s` linhas 91-94, `src/sha256/sha256_rv64.s`
> linhas 97, 129, 137, 165, 184-191

### 3.2 RV64 Stack Frame Overflow no SHA-256

**O bug:** O SHA-256 em RISC-V faz message schedule na stack: W[0..63] = 256
bytes. Inicialmente o frame era muito pequeno, e o array W invadia a area
onde registradores callee-saved estavam salvos.

**O sintoma:** Os valores de `s0`-`s11` eram corrompidos no meio da
funcao -- o state pointer e o data pointer viravam lixo.

**A correcao:** Calcular o frame exatamente:
```
W[0..63]  = 64 * 4 = 256 bytes    (sp+0 a sp+255)
s0-s11    = 12 * 8 = 96 bytes     (sp+264 a sp+352)
ra        = 1 * 8  = 8 bytes      (sp+360)
Total     = 360, arredondado a 368 (alinhamento 16 bytes)
```

**Exemplo** (`src/sha256/sha256_rv64.s`):
```asm
addi    sp, sp, -368
sd      ra, 360(sp)
sd      s0, 352(sp)
sd      s1, 344(sp)
# ...
sd      s11, 264(sp)

# W array: sp+0 a sp+255
# s11 esta em sp+264, nao sobrepoe W[63] em sp+252
```

**Regra:** Quando usar a stack para arrays grandes, desenhe o layout antes de
codificar. Confira que nenhum indice de array pode invadir registradores salvos.

### 3.3 RV64 RotWord -- Direcao da Rotacao

**O bug:** AES key expansion precisa de RotWord: rotacao de bytes a esquerda
em um word de 4 bytes. `[a0, a1, a2, a3]` vira `[a1, a2, a3, a0]`.

O problema: em **byte array** (memoria), "rotacao a esquerda" significa mover
bytes de enderecos altos para baixos. Mas em **registrador** little-endian,
a mesma operacao corresponde a um shift/rotate na direcao **oposta**.

**Em registrador little-endian:**
- Byte 0 (LSB) = a0, Byte 1 = a1, Byte 2 = a2, Byte 3 (MSB) = a3
- RotWord esquerda de byte-array = `srli` por 8 + mover LSB para MSB

**Codigo correto** (`src/aes/aes_rv64.s`):
```asm
# RotWord: [a0,a1,a2,a3] -> [a1,a2,a3,a0]
# Em registrador LE: a3 esta nos bits 31-24, a0 nos bits 7-0
andi    t4, t3, 0xFF           # extrai a0 (byte 0)
slli    t4, t4, 24             # move a0 para posicao MSB
srli    t5, t3, 8              # [a1,a2,a3] nos bits 0-23
or      t4, t4, t5             # [a1,a2,a3,a0]
```

**Regra:** Quando traduzir algoritmos que operam em byte-arrays para registradores,
desenhe os bytes com seus indices de bit. Confunda-se uma vez, documente,
nunca mais erre.

### 3.4 AArch64 w0/x0 Aliasing

**O bug:** Na funcao `dot_i8` (dot product INT8), o loop escalar usava `w0`
como acumulador. Mas `x0` continha o ponteiro para o array `a`. Ao escrever
em `w0`, os 32 bits superiores de `x0` eram zerados, corrompendo o ponteiro.

**Exemplo -- a versao ERRADA:**
```asm
// ERRADO: w0 e a metade baixa de x0 (que e o ponteiro!)
.Lscalar:
    ldrsb   w3, [x0], #1       // carrega byte de a (ok, incrementa x0)
    ldrb    w4, [x1], #1
    mul     w3, w3, w4
    add     w0, w0, w3          // BOOM: zera bits 63-32 de x0 (ponteiro!)
    subs    x2, x2, #1
    b.ne    .Lscalar
```

**Versao correta** (`src/ml/dot_aarch64.s`):
```asm
// CORRETO: usar w9 (scratch register) como acumulador
.Lscalar:
    ldrsb   w3, [x0], #1       // x0 preservado como ponteiro
    ldrb    w4, [x1], #1
    mul     w3, w3, w4
    add     w9, w9, w3          // acumula em w9, x0 intacto
    subs    x2, x2, #1
    b.ne    .Lscalar

.Ldone:
    mov     w0, w9              // transfere resultado para retorno
    ret
```

**Regra:** Em AArch64, NUNCA use `w0`-`w7` como scratch se o registrador
`x` correspondente ainda contem um ponteiro ou valor de 64 bits que voce precisa.
Use `w9`-`w15` (caller-saved) como scratch seguro.

### 3.5 x86_64 SHA-NI: Ordem dos Operandos do sha256msg1

**O bug:** `sha256msg1` tem uma interface nao-obvia. O pattern do message
schedule do SHA-256 gira entre 4 registradores (MSGTMP0-3), e a ordem
dos operandos de `sha256msg1` precisa seguir o padrao rotativo correto.

O Intel SHA-NI `sha256msg1 xmmA, xmmB` computa a sigma0 parcial
de W[i..i+3] usando W[i+4..i+7]. A armadilha e que o operando DESTINO
e atualizado in-place, entao a ordem importa.

**O pattern correto** (`src/sha256/sha256_x86_64.asm`):
```nasm
; Rounds 4-7: msg1 usa MSGTMP0(W[0-3]) com MSGTMP1(W[4-7])
sha256msg1 xmm3, xmm4          ; xmm3 = sigma0_partial(W[0-3], W[4-7])

; Rounds 8-11: msg1 usa MSGTMP1(W[4-7]) com MSGTMP2(W[8-11])
sha256msg1 xmm4, xmm5          ; xmm4 = sigma0_partial(W[4-7], W[8-11])

; Rounds 12-15: msg1 usa MSGTMP2(W[8-11]) com MSGTMP3(W[12-15])
sha256msg1 xmm5, xmm6          ; xmm5 = sigma0_partial(W[8-11], W[12-15])
```

O pattern roda: `(3,4)`, `(4,5)`, `(5,6)`, `(6,3)`, `(3,4)`, ...

Trocar a ordem dos operandos gera hash errado sem crash -- o tipo de bug
mais dificil de encontrar.

**Regra:** Para SHA-NI, siga o template do kernel Linux (`sha256_ni_asm.S`)
instrucao por instrucao. Nao tente "otimizar" a ordem sem entender o
dataflow completo do message schedule.

### 3.6 x86_64 NASM: vpdpbusd EVEX vs VEX

**O contexto:** `vpdpbusd` existe em duas versoes:
- **AVX-VNNI** (CPUID leaf 7, subleaf 1, EAX bit 4): encoding VEX
- **AVX-512 VNNI** (CPUID leaf 7, subleaf 0, ECX bit 11): encoding EVEX

NASM, por padrao, pode gerar o encoding EVEX se voce nao forcar VEX. O
encoding EVEX so funciona em CPUs com AVX-512, que sao raras em desktops.

**Solucao no projeto:** Em vez de usar `vpdpbusd` diretamente, emulamos
com `vpmaddubsw` + `vpmaddwd` (disponiveis em AVX2 basico), que funciona
em qualquer CPU com AVX2.

```nasm
; Equivalente a vpdpbusd ymm0, ymm1, ymm2:
vpmaddubsw  ymm1, ymm1, ymm2     ; u8*s8 -> s16 pairwise
vpmaddwd    ymm1, ymm1, ymm3     ; s16 pairwise add -> s32 (ymm3 = all 1s)
vpaddd      ymm0, ymm0, ymm1     ; accumulate
```

> **Arquivo:** `src/ml/dot_x86_64.asm` -- implementacao completa

**Regra:** Se voce precisa de maximo alcance de hardware, use a emulacao
AVX2. Se sabe que o target tem AVX-VNNI, use `{vex} vpdpbusd` para forcar
encoding VEX no NASM (prefix `{vex}`).

### 3.7 AArch64: Flags -march para Crypto

**O bug:** Instruir o assembler GAS a aceitar `aese`, `aesmc`, `sha256h`, etc.
requer a flag `-march=armv8-a+crypto+sha2`. Sem ela, o assembler rejeita
as instrucoes com "unrecognized instruction".

**No Makefile** (`Makefile`):
```makefile
ifeq ($(ARCH),aarch64)
  ASFLAGS  := -g -march=armv8-a+crypto+sha2
endif
```

Isso nao e um "bug" no sentido classico, mas queima tempo de quem nunca
usou instrucoes crypto em ARM. O erro do assembler e criptico e nao
sugere a solucao.

**Detalhe:** Em GCC (quando compilando C com inline assembly), voce precisaria
de `__attribute__((target("crypto,sha2")))` ou `-march=armv8-a+crypto+sha2`
nas CFLAGS. No GAS puro (`.s`), e flag do assembler.

> **Arquivo:** `Makefile` linha 49

**Regra:** Sempre verifique que as flags de extensao estao setadas para
instrucoes especializadas. Cada arquitetura tem suas extensoes opcionais:
- x86_64: NASM nao precisa de flags (reconhece tudo), mas o CPU precisa suportar
- AArch64: GAS precisa de `-march=armv8-a+<extensoes>`
- RISC-V: GAS precisa de `-march=rv64gc` ou extensoes especificas

---

## 4. SIMD / NEON / AVX2

SIMD (Single Instruction, Multiple Data) processa multiplos dados em
paralelo. Em vez de XOR byte a byte, voce faz XOR de 16 ou 32 bytes
de uma vez.

### 4.1 Como Pensar em Vetorizacao

A pergunta fundamental: **sua operacao e "embarrassingly parallel"?**
Ou seja, cada elemento do output depende apenas do elemento correspondente
do input?

| Operacao        | Paralelizavel? | Por que?                    |
|-----------------|----------------|-----------------------------|
| XOR cipher      | Sim            | `out[i] = data[i] ^ key[i%kl]` |
| Hex encode      | Sim            | Cada byte vira 2 hex chars independentes |
| FNV-1a hash     | Nao            | Cada passo depende do anterior |
| CRC-32          | Parcial        | Pode usar carry-less multiply |
| Dot product     | Sim (reducao)  | Multiplica em paralelo, soma no final |
| ReLU            | Sim            | `max(0, x)` por byte independente |

### 4.2 XOR Cipher Vetorizado

O caso mais simples. Compare escalar vs SIMD:

**Escalar** (qualquer arch): processa 1 byte por ciclo.

**AVX2** (`src/xor_cipher/xor_cipher_x86_64_avx2.asm`): 32 bytes por iteracao:
```nasm
.avx2_loop:
    vmovdqu ymm1, [rdi]        ; load 32 bytes de dados
    vpxor   ymm1, ymm1, ymm0   ; XOR com chave expandida (32 bytes)
    vmovdqu [rdi], ymm1        ; store resultado
    add     rdi, 32
    sub     rsi, 32
    cmp     rsi, 32
    jae     .avx2_loop
```

**NEON** (`src/xor_cipher/xor_cipher_aarch64_simd.s`): 16 bytes por iteracao:
```asm
.Lsimd_loop:
    ld1     {v1.16b}, [x0]            // load 16 bytes
    eor     v1.16b, v1.16b, v0.16b    // XOR com chave expandida
    st1     {v1.16b}, [x0], #16       // store e avanca
    subs    x1, x1, #16
    cmp     x1, #16
    b.hs    .Lsimd_loop
```

**Padrao comum:** loop SIMD + cleanup escalar para os bytes restantes.

### 4.3 Hex Encode com Lookup Paralelo

A tecnica matadora: usar `pshufb`/`vpshufb` (x86) ou `tbl` (ARM) como
lookup table de 16 entradas. Cada nibble (4 bits) vira um caractere hex.

**Ideia central:**
1. Carrega tabela `"0123456789abcdef"` em um registrador SIMD
2. Separa cada byte em high nibble e low nibble
3. Usa cada nibble como indice na tabela (shuffle)
4. Intercala high e low em ordem correta

**AVX2** (`src/hex/hex_x86_64_avx2.asm`):
```nasm
; Tabela hex em ymm2 (broadcast em ambas lanes)
vmovdqa     xmm2, [rel hex_lut_avx2]
vinserti128 ymm2, ymm2, xmm2, 1

; Split nibbles
vpsrlw  ymm1, ymm0, 4          ; high nibbles
vpand   ymm1, ymm1, ymm3       ; mascara 0x0F
vpand   ymm0, ymm0, ymm3       ; low nibbles

; Lookup paralelo -- 32 lookups simultaneos!
vpshufb ymm4, ymm2, ymm1       ; hex chars para high nibbles
vpshufb ymm5, ymm2, ymm0       ; hex chars para low nibbles

; Interleave
vpunpcklbw ymm0, ymm4, ymm5    ; intercala bytes pares
vpunpckhbw ymm1, ymm4, ymm5    ; intercala bytes impares
```

**NEON** (`src/hex/hex_aarch64_simd.s`):
```asm
; Tabela hex em v0
ld1     {v0.16b}, [x5]          ; "0123456789abcdef"

; Split e lookup
ushr    v2.16b, v1.16b, #4     ; high nibbles
and     v1.16b, v1.16b, v3.16b ; low nibbles
tbl     v4.16b, {v0.16b}, v2.16b  ; lookup high
tbl     v5.16b, {v0.16b}, v1.16b  ; lookup low

; Interleave com zip
zip1    v6.16b, v4.16b, v5.16b    ; primeiros 16 chars
zip2    v7.16b, v4.16b, v5.16b    ; proximos 16 chars
```

Note a diferenca: `vpshufb` e `tbl` fazem a mesma coisa (byte shuffle com
lookup table), mas `tbl` e mais flexivel (pode usar ate 4 registradores
como tabela).

### 4.4 Horizontal Sum (Reducao)

Depois de acumular em paralelo, voce precisa somar todos os lanes.
E a parte mais chata de SIMD.

**AVX2** (de `src/ml/dot_x86_64.asm`):
```nasm
; ymm0 tem 8 x int32. Queremos a soma.
vextracti128 xmm1, ymm0, 1     ; xmm1 = upper 128 bits
vpaddd      xmm0, xmm0, xmm1   ; 4 dwords
vpshufd     xmm1, xmm0, 0x0E   ; { [2],[3], ?, ? }
vpaddd      xmm0, xmm0, xmm1   ; 2 dwords
vpshufd     xmm1, xmm0, 0x01   ; { [1], ?, ?, ? }
vpaddd      xmm0, xmm0, xmm1   ; 1 dword
vmovd       eax, xmm0           ; extrair resultado
```

**NEON** (de `src/ml/dot_aarch64.s`):
```asm
; v4.4s tem 4 x int32. Queremos a soma.
addp        v4.4s, v4.4s, v4.4s    ; [a+b, c+d, a+b, c+d]
addp        v4.4s, v4.4s, v4.4s    ; [sum, sum, sum, sum]
mov         w9, v4.s[0]            ; extrair
```

`addp` (pairwise add) e mais elegante que a cascata x86, mas ambos fazem
log2(N) passos de reducao.

### 4.5 Regra do vzeroupper

Em x86_64, SEMPRE chame `vzeroupper` antes de retornar de uma funcao que
usou instrucoes AVX (ymm). Sem isso, ha uma penalidade de performance
(SSE-AVX transition penalty) que pode afetar TODO o codigo chamador.

```nasm
.done:
    vzeroupper      ; OBRIGATORIO apos usar ymm
    ret
```

Isso nao existe em AArch64 (NEON nao tem esse problema).

---

## 5. Debugging Assembly

### 5.1 Ferramentas Essenciais

**objdump** -- ver o disassembly:
```bash
# x86_64 nativo
objdump -d -M intel build/x86_64/toolkit | less

# AArch64 cross
aarch64-linux-gnu-objdump -d build/aarch64/toolkit | less

# RISC-V cross
riscv64-linux-gnu-objdump -d build/rv64/toolkit | less
```

**GDB** -- debug nativo (x86_64):
```bash
gdb ./build/x86_64/test_toolkit
(gdb) break fnv1a_hash
(gdb) run
(gdb) info registers          # ver todos os registradores
(gdb) si                       # step instruction
(gdb) x/16xb $rdi             # examinar 16 bytes em rdi
(gdb) p/x $rax                # print rax em hex
```

**GDB + QEMU** -- debug cross-arch:
```bash
# Terminal 1: QEMU com gdbserver
qemu-aarch64 -g 1234 ./build/aarch64/test_toolkit

# Terminal 2: GDB remoto
gdb-multiarch ./build/aarch64/test_toolkit
(gdb) target remote :1234
(gdb) break sha256_block
(gdb) continue
```

Para RISC-V:
```bash
qemu-riscv64 -g 1234 ./build/rv64/test_toolkit
gdb-multiarch ./build/rv64/test_toolkit
(gdb) target remote :1234
```

### 5.2 Tecnicas de Debug

**1. Printf debugging em assembly:**

Nao faca. Seriamente. Use GDB. Inserir chamadas a printf em assembly e
propenso a corromper registradores e a stack.

**2. Comparar output com implementacao de referencia:**

O projeto tem testes em C que comparam o output assembly com vetores de teste
conhecidos (NIST para SHA-256/AES, RFC para base64/CRC32).

```bash
make test ARCH=x86_64       # testa nativo
make test ARCH=aarch64      # testa via QEMU
make test ARCH=rv64         # testa via QEMU
make test-all               # testa tudo
```

**3. Isolar o bug com inputs minimos:**

Os testes em `tests/test_crypto_hw.c` usam vetores de teste NIST.
Se o SHA-256 falha, compare round por round colocando breakpoints
no loop de compressao.

**4. Watch registers em loop:**

Em GDB, para ver um registrador mudar a cada iteracao:
```
(gdb) display/x $s2
(gdb) si
# agora mostra s2 a cada step
```

**5. Verificar stack frame:**

Se suspeita de stack corruption (como o bug 3.2):
```
(gdb) x/48xg $sp    # examinar 48 qwords na stack
```

### 5.3 Erros Comuns por Arquitetura

| Arch    | Sintoma                    | Causa provavel                           |
|---------|----------------------------|------------------------------------------|
| x86_64  | SIGILL                     | Instrucao requer extensao ausente (AES-NI, SHA-NI, AVX2) |
| x86_64  | Resultado errado silencioso| Esqueceu `vzeroupper`, mixing SSE/AVX    |
| AArch64 | Assembler error            | Falta `-march=armv8-a+crypto+sha2`       |
| AArch64 | Resultado truncado/errado  | Usou `w` quando precisava de `x` ou vice-versa |
| RV64    | SIGSEGV                    | `lw` em vez de `lwu` (sign extension)    |
| RV64    | Resultado errado           | Esqueceu de mascarar 32 bits (`slli+srli`)|
| Todos   | Stack corruption           | Frame pequeno demais ou offset errado    |
| Todos   | Registrador callee-saved destruido | Esqueceu de salvar/restaurar     |

---

## 6. Calling Conventions Deep Dive

Entender calling conventions e obrigatorio. Erre aqui e sua funcao corrompe
o programa chamador silenciosamente.

### 6.1 System V AMD64 (x86_64 Linux)

**Argumentos inteiros:** `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` (nessa ordem).
Argumentos extras vao na stack.

**Argumentos float/SIMD:** `xmm0`-`xmm7`.

**Retorno:** `rax` (inteiro), `xmm0` (float/SIMD).

**Callee-saved (voce DEVE preservar):** `rbx`, `rbp`, `r12`-`r15`.
**Caller-saved (pode destruir):** `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`-`r11`.

**Stack alignment:** DEVE ser 16-byte aligned no ponto do `call`.
Apos o `call`, `rsp` esta desalinhado por 8 (return address).

**Exemplo pratico** (`src/ct/ct_x86_64.asm`):
```nasm
; ct_lookup usa 5 callee-saved registers
ct_lookup:
    push    rbx         ; salvar
    push    r12
    push    r13
    push    r14
    push    r15
    ; ... usa rbx, r12-r15 livremente ...
    pop     r15         ; restaurar na ordem inversa
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
```

**Red zone:** Os 128 bytes abaixo de `rsp` sao a "red zone" -- voce pode
usa-los sem ajustar `rsp`, mas APENAS em funcoes leaf (que nao chamam outras).

### 6.2 AAPCS64 (AArch64)

**Argumentos inteiros:** `x0`-`x7` (8 registradores! Mais que x86).
**Retorno:** `x0` (e `x1` para retorno de 128 bits).

**Callee-saved:** `x19`-`x28`, `d8`-`d15` (low 64 bits dos SIMD).
**Caller-saved:** `x0`-`x18`, `d0`-`d7`, `d16`-`d31`.

**Stack alignment:** 16 bytes SEMPRE (inclusive dentro da funcao).

**`stp`/`ldp` idiom:**
```asm
; Prologo tipico
stp     x19, x20, [sp, #-48]!   // pre-decrement, salva par
stp     x21, x22, [sp, #16]
stp     x23, x24, [sp, #32]

; Epilogo
ldp     x23, x24, [sp, #32]
ldp     x21, x22, [sp, #16]
ldp     x19, x20, [sp], #48     // post-increment
ret
```

> **Arquivo:** `src/ct/ct_aarch64.s` funcao `ct_lookup` -- exemplo completo
> de salvar/restaurar callee-saved.

**Registradores SIMD callee-saved:** Apenas `d8`-`d15` (os 64 bits baixos).
Se voce usa `v8`-`v15` com 128 bits, precisa salvar/restaurar.

**Exemplo** (`src/sha256/sha256_aarch64.s`):
```asm
; SHA-256 usa v8-v15 (callee-saved SIMD)
stp     d8, d9, [sp, #-64]!
stp     d10, d11, [sp, #16]
stp     d12, d13, [sp, #32]
stp     d14, d15, [sp, #48]
; ...
ldp     d14, d15, [sp, #48]
ldp     d12, d13, [sp, #32]
ldp     d10, d11, [sp, #16]
ldp     d8, d9, [sp], #64
```

### 6.3 RISC-V (RV64 LP64)

**Argumentos inteiros:** `a0`-`a7` (8 registradores).
**Retorno:** `a0` (e `a1` para 128 bits).

**Callee-saved:** `s0`-`s11`, `ra`.
**Caller-saved (temporarios):** `t0`-`t6`, `a0`-`a7`.

**Stack alignment:** 16 bytes.

**Diferenca crucial vs x86/ARM:** RISC-V NAO tem push/pop. Voce ajusta `sp`
explicitamente e usa `sd`/`ld`.

```asm
; Prologo SHA-256 RISC-V (salvando 13 registradores)
addi    sp, sp, -368
sd      ra, 360(sp)
sd      s0, 352(sp)
sd      s1, 344(sp)
; ...
sd      s11, 264(sp)
```

**Nao esqueca `ra`!** Em x86, `ret` pega o retorno da stack automaticamente.
Em RISC-V, `ret` e alias para `jalr zero, ra, 0` -- usa o registrador `ra`.
Se voce chama outra funcao (nao-leaf), DEVE salvar e restaurar `ra`.

### 6.4 Tabela Resumo

| Aspecto            | x86_64 System V      | AArch64 AAPCS64      | RISC-V RV64         |
|--------------------|-----------------------|-----------------------|---------------------|
| Args inteiros      | rdi,rsi,rdx,rcx,r8,r9| x0-x7                | a0-a7               |
| Retorno            | rax                   | x0                   | a0                  |
| Callee-saved       | rbx,rbp,r12-r15      | x19-x28,d8-d15       | s0-s11,ra           |
| Stack align        | 16 (no call)          | 16 (sempre)          | 16                  |
| Link register      | Stack (push by call)  | x30/lr               | ra (x1)             |
| Push/pop           | push/pop              | stp/ldp              | Manual (sd/ld+addi) |
| Red zone           | 128 bytes             | Nao                  | Nao                 |
| Registradores GP   | 16                    | 31                   | 32 (x0=zero)        |

---

## 7. Instrucoes Criptograficas

Hardware crypto e 10-50x mais rapido que software. Cada arquitetura tem sua
abordagem.

### 7.1 x86_64: AES-NI

Instrucoes: `aesenc`, `aesenclast`, `aesdec`, `aesdeclast`, `aesimc`,
`aeskeygenassist`.

**Conceito:** Cada instrucao faz UM round completo do AES (SubBytes +
ShiftRows + MixColumns + AddRoundKey) em uma unica instrucao.

**Encrypt** (`src/aes/aes_x86_64.asm`):
```nasm
movdqu  xmm0, [rdi]             ; load plaintext
pxor    xmm0, [rdx]             ; XOR com round key 0 (whitening)

aesenc  xmm0, [rdx + 16]        ; round 1 (SubBytes+ShiftRows+MixColumns+AddRoundKey)
aesenc  xmm0, [rdx + 32]        ; round 2
; ... rounds 3-9 ...
aesenclast xmm0, [rdx + 160]    ; round 10 (sem MixColumns)

movdqu  [rsi], xmm0             ; store ciphertext
```

**Key expansion** usa `aeskeygenassist` que faz SubWord + RotWord + RCON
parcialmente, mas voce ainda precisa fazer o XOR cascade manualmente.

**Decrypt** precisa de `aesimc` para converter round keys do schedule
forward para o inverse schedule:
```nasm
movdqa  xmm1, [rdx + 144]
aesimc  xmm1, xmm1          ; InvMixColumns na round key
aesdec  xmm0, xmm1          ; round de decrypt
```

### 7.2 x86_64: SHA-NI

Instrucoes: `sha256rnds2`, `sha256msg1`, `sha256msg2`.

**Conceito:** `sha256rnds2` faz 2 rounds do SHA-256 de uma vez. Precisa do
state em dois registradores (ABEF em xmm1, CDGH em xmm2) e o message+K
em xmm0 (operando implicito!).

**Padrao por grupo de 4 rounds** (`src/sha256/sha256_x86_64.asm`):
```nasm
; Rounds N a N+3 (com message schedule)
movdqa  xmm0, xmmW             ; W[i..i+3]
paddd   xmm0, [rax + offset]   ; W + K
sha256rnds2 xmm2, xmm1         ; 2 rounds (low half de xmm0)
pshufd  xmm0, xmm0, 0x0E       ; swap halves
sha256rnds2 xmm1, xmm2         ; mais 2 rounds (high half)
sha256msg1 xmmPrev, xmmW        ; start message schedule
```

**Detalhe critico:** O state do SHA-256 nao e armazenado como [A,B,C,D,E,F,G,H].
SHA-NI usa [A,B,E,F] e [C,D,G,H]. A conversao no inicio/fim e feita com
`pshufd` + `palignr` + `pblendw`.

### 7.3 AArch64: ARMv8 Crypto Extension

#### AES

Instrucoes: `aese`, `aesmc`, `aesd`, `aesimc`.

**Diferenca crucial do x86:** As instrucoes ARMv8 AES fazem coisas DIFERENTES:
- `aese Vd, Vn` = AddRoundKey(Vd, Vn) DEPOIS SubBytes+ShiftRows
- `aesmc Vd, Vn` = MixColumns (separado!)

Enquanto x86 `aesenc` faz tudo junto, ARM separa em duas instrucoes.
O encrypt fica:

```asm
; AES encrypt round (ARMv8)
aese    v0.16b, v1.16b      ; AddRoundKey + SubBytes + ShiftRows
aesmc   v0.16b, v0.16b      ; MixColumns

; Ultimo round: sem MixColumns
aese    v0.16b, v18.16b     ; AddRoundKey + SubBytes + ShiftRows
eor     v0.16b, v0.16b, v19.16b  ; XOR com ultima round key
```

> **Arquivo:** `src/aes/aes_aarch64.s` -- exemplo completo com key expansion
> usando o trick de `aese` com vetor zero para aplicar SubBytes.

**Key expansion trick:** ARM nao tem `aeskeygenassist`. O truque e usar
`aese v1.16b, v_zero.16b` que aplica SubBytes ao conteudo de v1 (porque
AddRoundKey com zero = nop). Depois voce faz RotWord manualmente com `ext`.

#### SHA-256

Instrucoes: `sha256h`, `sha256h2`, `sha256su0`, `sha256su1`.

`sha256h` e `sha256h2` juntas fazem 4 rounds do SHA-256.
`sha256su0`/`sha256su1` fazem o message schedule.

```asm
; 4 rounds SHA-256 (ARMv8)
ld1     {v4.4s}, [x2], #16     ; K[i..i+3]
add     v4.4s, v4.4s, v0.4s    ; W + K
sha256h     q8, q9, v4.4s      ; hash part 1
sha256h2    q9, q10, v4.4s     ; hash part 2
sha256su0   v0.4s, v1.4s       ; message schedule part 1
sha256su1   v0.4s, v2.4s, v3.4s ; message schedule part 2
```

> **Arquivo:** `src/sha256/sha256_aarch64.s`

### 7.4 RISC-V: Tudo em Software (por enquanto)

RISC-V tem extensoes crypto (Zkn, Zknd, Zkne para AES; Zknh para SHA),
mas poucos chips implementam. Este projeto usa implementacao puramente
escalar:

- **AES:** T-table (lookup de 4 tabelas de 256 entries)
- **SHA-256:** Loop de 64 rounds com rotacoes manuais via slli/srli

A falta de SIMD e extensoes crypto torna RISC-V muito mais lento para crypto.
Mas e excelente para **aprender**, porque voce ve cada operacao.

> **Arquivos:** `src/aes/aes_rv64.s`, `src/sha256/sha256_rv64.s`

---

## 8. ML/AI em Assembly

O projeto implementa primitivas basicas de inferencia em INT8 --
o tipo de operacao que roda dentro de redes neurais quantizadas.

### 8.1 Dot Product INT8

O cenario: voce tem dois vetores, um `int8_t` (pesos) e outro `uint8_t`
(ativacoes). Precisa do produto escalar como `int32_t`.

Em C:
```c
int32_t dot_i8(const int8_t *a, const uint8_t *b, size_t len) {
    int32_t sum = 0;
    for (size_t i = 0; i < len; i++)
        sum += (int32_t)a[i] * (int32_t)b[i];
    return sum;
}
```

### 8.2 vpmaddubsw + vpmaddwd = vpdpbusd

A instrucao dos sonhos e `vpdpbusd` (AVX-VNNI ou AVX-512 VNNI), que
faz dot product de uint8*int8 direto para int32. Mas ela nao existe em
AVX2 basico.

A emulacao com AVX2 (`src/ml/dot_x86_64.asm`):

```nasm
; ymm1 = 32 unsigned bytes de b
; ymm2 = 32 signed bytes de a
vpmaddubsw  ymm1, ymm1, ymm2   ; u8*s8 -> s16, pairwise add
; Resultado: 16 x int16 (cada um = b[2i]*a[2i] + b[2i+1]*a[2i+1])

vpmaddwd    ymm1, ymm1, ymm3   ; s16 pairwise add -> s32
; ymm3 = vetor de 1s (word), entao isso e apenas soma pairwise
; Resultado: 8 x int32

vpaddd      ymm0, ymm0, ymm1   ; acumula no totalizador
```

**Passo a passo:**

1. `vpmaddubsw`: Pega pares de bytes (unsigned * signed), multiplica,
   soma pares adjacentes. 32 bytes -> 16 words.

2. `vpmaddwd`: Pega pares de words, multiplica por 1 (vetor de 1s),
   soma adjacentes. 16 words -> 8 dwords. (Sem o vetor de 1s, voce
   poderia fazer weighted sum.)

3. `vpaddd`: Acumula no vetor totalizador.

No final, horizontal sum dos 8 dwords para um unico int32.

### 8.3 NEON: Widen e Accumulate

AArch64 nao tem equivalente direto de `vpmaddubsw`. A estrategia e
diferente: widen (estender) para int16, multiplicar, e acumular
com `smlal`:

```asm
; v0.16b = 16 signed bytes de a
; v1.16b = 16 unsigned bytes de b
sxtl        v2.8h, v0.8b       ; sign-extend low 8 bytes -> int16
uxtl        v5.8h, v1.8b       ; zero-extend low 8 bytes -> int16

smlal       v4.4s, v2.4h, v5.4h    ; multiply-accumulate low 4
smlal2      v4.4s, v2.8h, v5.8h    ; multiply-accumulate high 4
```

`smlal` (Signed Multiply-Accumulate Long) faz `dst += src1 * src2` com
widening (int16 * int16 -> int32).

> **Arquivo:** `src/ml/dot_aarch64.s` -- versao completa com 4 `smlal`
> por iteracao (16 bytes) e cleanup escalar.

### 8.4 ReLU em Uma Instrucao

ReLU (`max(0, x)`) e trivial em SIMD:

**AVX2** (`src/ml/relu_x86_64.asm`):
```nasm
vpxor       ymm0, ymm0, ymm0   ; zero
vpmaxsb     ymm1, ymm1, ymm0   ; max(x, 0) para cada byte, signed
```

`vpmaxsb` compara signed bytes e pega o maximo. Uma instrucao para 32 ReLUs.

**AArch64 NEON:**
```asm
movi    v0.16b, #0
smax    v1.16b, v1.16b, v0.16b  ; max(x, 0) por byte signed
```

### 8.5 GEMM (Matrix Multiply)

`src/ml/gemm_x86_64.asm` implementa C[M*N] = A[M*K] * B[K*N] com triple loop
escalar. Em producao, voce usaria SIMD com tiling (processar sub-blocos que
cabem no cache), mas o escalar serve para validar corretude.

A versao escalar e identica em todas as 3 archs -- muda so a sintaxe.

---

## 9. Dicas para Trabalhar com Claude em Assembly

Claude pode ajudar muito com assembly, mas precisa de contexto preciso.
Assembly e uma linguagem onde cada detalhe importa.

### 9.1 Sempre Especifique a Arquitetura

**Ruim:** "Escreva uma funcao de hash em assembly"
**Bom:** "Escreva fnv1a_hash para RISC-V 64 (GAS), seguindo a calling convention
RV64 LP64. Argumentos: a0 = const uint8_t *data, a1 = size_t len. Retorno em a0."

### 9.2 Forneca a ABI Completa

Diga quais registradores sao usados para argumentos, quais sao callee-saved,
e o que a funcao deve retornar. Exemplo:

```
Plataforma: AArch64, AAPCS64
Funcao: void ct_select_buf(uint8_t *out, const uint8_t *a, const uint8_t *b,
                           size_t len, uint64_t flag)
Registradores: x0=out, x1=a, x2=b, x3=len, x4=flag
Restricoes: constant-time, sem branches em flag, sem acesso
            data-dependent a memoria
```

### 9.3 Mostre o Register Allocation

Se voce ja decidiu quais registradores usar, diga:

```
Register allocation:
  s0 = state pointer (preserved across rounds)
  s1 = data pointer
  s2-s10 = working variables a,b,c,d,e,f,g,h
  s11 = K constants base address
  s9 = round counter
  t0-t6 = scratch
```

Isso evita que Claude invente uma alocacao diferente que conflita com seu codigo.

### 9.4 Especifique o Assembler e Sintaxe

- "NASM, Intel syntax" (para x86_64)
- "GAS (GNU as), ARM unified syntax" (para AArch64)
- "GAS, RISC-V" (para RV64)

Cada assembler tem peculiaridades: NASM usa `[rdi]` para memoria, GAS usa
`(%rdi)` (AT&T) ou `[x0]` (ARM). Misturar gera codigo que nao compila.

### 9.5 Peca Side-by-Side

Uma tecnica poderosa: peca a mesma funcao nas 3 arquiteturas de uma vez.
Claude pode comparar as abordagens e apontar onde uma arch precisa de
tratamento especial.

```
Implemente ct_is_zero(uint64_t x) -> uint64_t nas 3 archs:
- x86_64 NASM: use test+sete+movzx
- AArch64 GAS: use cmp+cset
- RISC-V GAS: use seqz
```

### 9.6 Peca Revisao de Bugs Especificos

Assembly nao tem type checker. Diga exatamente o que esta errado:

```
Bug: meu AES decrypt em RISC-V produz output errado.
Encrypt funciona. O decrypt recebe as mesmas round keys.
Suspeito que a ordem dos rounds ou a inversao de S-box esta errada.
Aqui esta o codigo: [cola o codigo]
```

### 9.7 Use Vetores de Teste

Sempre forneca expected output:

```
Input:  key = 2b7e151628aed2a6abf7158809cf4f3c
        plaintext = 3243f6a8885a308d313198a2e0370734
Expected ciphertext: 3925841d02dc09fbdc118597196a0b32
Meu output: [o que voce recebeu]
```

Isso permite que Claude identifique exatamente em qual round o erro ocorre.

### 9.8 Cuidados com Alucinacao

Claude pode:
- Inventar instrucoes que nao existem (`vpmaddubsd` nao existe)
- Trocar a ordem dos operandos (especialmente NASM vs GAS)
- Esquecer de salvar callee-saved registers
- Esquecer `vzeroupper` apos AVX
- Usar `lw` em vez de `lwu` no RISC-V

Sempre verifique com a documentacao oficial (Intel SDM, ARM ARM, RISC-V ISA spec)
e, mais importante, **compile e teste**.

---

## 10. Referencia Rapida

### 10.1 x86_64 -- Instrucoes Mais Usadas

```
; Movimento
mov     rax, rbx                ; copia
movzx   eax, byte [rdi]        ; load byte, zero-extend
movsx   eax, byte [rdi]        ; load byte, sign-extend
lea     rax, [rdi + rsi*4]     ; load effective address (calculo sem memory access)

; Aritmetica
add     rax, rbx
sub     rax, rbx
imul    rax, rbx                ; signed multiply
inc     rdi                     ; rdi++
dec     rsi                     ; rsi--
neg     rax                     ; rax = -rax

; Logica
and     rax, rbx
or      rax, rbx
xor     rax, rbx
not     rax
shl     rax, cl                 ; shift left by cl
shr     rax, cl                 ; shift right logical
sar     rax, cl                 ; shift right arithmetic

; Comparacao e branch
test    rax, rax                ; AND sem salvar resultado, seta flags
cmp     rax, rbx                ; SUB sem salvar resultado, seta flags
je/jz   label                   ; jump if equal/zero
jne/jnz label                   ; jump if not equal/not zero
jb/jl   label                   ; jump if below/less
ja/jg   label                   ; jump if above/greater

; Conditional move (branchless)
cmovz   rax, rbx                ; rax = rbx if ZF=1
cmovnz  rax, rbx                ; rax = rbx if ZF=0

; Set byte
sete    al                      ; al = 1 if ZF
setc    al                      ; al = 1 if CF

; Stack
push    rax
pop     rax

; Chamada
call    func
ret

; SIMD (SSE2/AVX2)
movdqu  xmm0, [rdi]            ; load 128 bits unaligned
vmovdqu ymm0, [rdi]            ; load 256 bits unaligned
pxor    xmm0, xmm1             ; XOR 128 bits
vpxor   ymm0, ymm1, ymm2      ; XOR 256 bits
paddd   xmm0, xmm1             ; add packed dwords (128 bit)
vpaddd  ymm0, ymm1, ymm2      ; add packed dwords (256 bit)
pshufb  xmm0, xmm1             ; byte shuffle (lookup table!)
vpshufb ymm0, ymm1, ymm2      ; byte shuffle 256 bit

; Crypto
aesenc      xmm0, xmm1         ; AES round
aesenclast  xmm0, xmm1         ; AES final round
sha256rnds2 xmm0, xmm1         ; SHA-256 2 rounds (xmm0 = implicit msg)

; Housekeeping
vzeroupper                      ; OBRIGATORIO apos usar ymm
```

### 10.2 AArch64 -- Instrucoes Mais Usadas

```
// Movimento
mov     x0, x1                  // copia registrador
mov     x0, #42                 // imediato (16 bits por vez)
movk    x0, #0x1234, lsl #16   // set 16 bits sem apagar resto
ldr     x0, [x1]               // load 64 bits
ldrb    w0, [x1]               // load byte, zero-extend
ldrsb   w0, [x1]               // load byte, sign-extend
str     x0, [x1]               // store 64 bits
strb    w0, [x1]               // store byte
adr     x0, label              // load PC-relative address

// Aritmetica
add     x0, x1, x2
sub     x0, x1, x2
mul     x0, x1, x2
neg     x0, x1                  // x0 = -x1
madd    x0, x1, x2, x3         // x0 = x1*x2 + x3

// Logica
and     x0, x1, x2
orr     x0, x1, x2
eor     x0, x1, x2             // XOR
mvn     x0, x1                  // NOT
lsl     x0, x1, #n
lsr     x0, x1, #n
asr     x0, x1, #n

// Comparacao e branch
cmp     x0, x1                  // seta flags
b.eq    label                   // branch if equal
b.ne    label                   // branch if not equal
b.lt    label                   // branch if less than (signed)
b.lo    label                   // branch if lower (unsigned)
b.hs    label                   // branch if higher or same (unsigned)
cbz     x0, label               // branch if zero (nao precisa de cmp!)
cbnz    x0, label               // branch if not zero

// Conditional select (branchless!)
csel    x0, x1, x2, eq         // x0 = x1 if eq, x2 otherwise
cset    x0, eq                  // x0 = 1 if eq, 0 otherwise

// Stack
stp     x0, x1, [sp, #-16]!    // push pair
ldp     x0, x1, [sp], #16      // pop pair

// Chamada
bl      func                    // branch and link (call)
ret                              // return via lr

// NEON/SIMD
ld1     {v0.16b}, [x0]         // load 128 bits
st1     {v0.16b}, [x0]         // store 128 bits
eor     v0.16b, v1.16b, v2.16b // XOR 128 bits
add     v0.4s, v1.4s, v2.4s    // add packed int32
zip1    v0.16b, v1.16b, v2.16b // interleave low halves
zip2    v0.16b, v1.16b, v2.16b // interleave high halves
tbl     v0.16b, {v1.16b}, v2.16b // byte lookup table!
sxtl    v0.8h, v1.8b           // sign extend bytes -> halfwords
uxtl    v0.8h, v1.8b           // zero extend bytes -> halfwords
smlal   v0.4s, v1.4h, v2.4h   // multiply-accumulate long
addp    v0.4s, v1.4s, v2.4s   // pairwise add
rev32   v0.16b, v1.16b         // byte-swap within 32-bit elements

// Crypto
aese    v0.16b, v1.16b         // AES round (AddRK + SubBytes + ShiftRows)
aesmc   v0.16b, v1.16b         // AES MixColumns
sha256h     q0, q1, v2.4s      // SHA-256 hash update part 1
sha256h2    q0, q1, v2.4s      // SHA-256 hash update part 2
sha256su0   v0.4s, v1.4s       // SHA-256 schedule update part 1
sha256su1   v0.4s, v1.4s, v2.4s // SHA-256 schedule update part 2
```

### 10.3 RISC-V 64 -- Instrucoes Mais Usadas

```
# Movimento
mv      rd, rs                  # copia (pseudo: addi rd, rs, 0)
li      rd, imm                 # load immediate (qualquer tamanho)
la      rd, symbol              # load address (pseudo)

# Load/Store
lb      rd, off(rs)             # load byte signed
lbu     rd, off(rs)             # load byte unsigned
lw      rd, off(rs)             # load word SIGNED (cuidado!)
lwu     rd, off(rs)             # load word UNSIGNED (use para uint32!)
ld      rd, off(rs)             # load doubleword
sb      rs, off(rd)             # store byte
sw      rs, off(rd)             # store word
sd      rs, off(rd)             # store doubleword

# Aritmetica
add     rd, rs1, rs2
addi    rd, rs1, imm            # add immediate
sub     rd, rs1, rs2
mul     rd, rs1, rs2
neg     rd, rs                  # pseudo: sub rd, zero, rs

# Logica
and     rd, rs1, rs2
andi    rd, rs1, imm
or      rd, rs1, rs2
xor     rd, rs1, rs2
not     rd, rs                  # pseudo: xori rd, rs, -1
slli    rd, rs, shamt           # shift left logical immediate
srli    rd, rs, shamt           # shift right logical immediate
srai    rd, rs, shamt           # shift right arithmetic immediate

# Extensao de sinal
sext.w  rd, rs                  # sign-extend word (pseudo: addiw rd, rs, 0)

# Mascarar para 32 bits (idiom RISC-V para uint32 em registrador 64 bit)
slli    rd, rs, 32
srli    rd, rd, 32              # zero-extend word

# Branch
beq     rs1, rs2, label         # branch if equal
bne     rs1, rs2, label         # branch if not equal
blt     rs1, rs2, label         # branch if less (signed)
bltu    rs1, rs2, label         # branch if less (unsigned)
bge     rs1, rs2, label
beqz    rs, label               # pseudo: beq rs, zero, label
bnez    rs, label               # pseudo: bne rs, zero, label

# Set on condition (branchless)
seqz    rd, rs                  # rd = (rs == 0) ? 1 : 0
snez    rd, rs                  # rd = (rs != 0) ? 1 : 0
slt     rd, rs1, rs2            # rd = (rs1 < rs2) ? 1 : 0

# Chamada
call    func                    # pseudo: auipc + jalr
ret                              # pseudo: jalr zero, ra, 0
j       label                   # pseudo: jal zero, label

# Stack (manual)
addi    sp, sp, -N              # allocate
sd      ra, off(sp)             # save return address
ld      ra, off(sp)             # restore
addi    sp, sp, N               # deallocate
```

### 10.4 Diretivas Comuns

| Proposito              | NASM (x86_64)                | GAS (AArch64/RV64)             |
|------------------------|------------------------------|--------------------------------|
| Secao de codigo        | `section .text`              | `.text`                        |
| Secao de dados RO      | `section .rodata`            | `.section .rodata`             |
| Exportar simbolo       | `global func`                | `.global func`                 |
| Tipo de funcao         | (nao necessario)             | `.type func, %function` (ARM) / `@function` (RV) |
| Tamanho de funcao      | (nao necessario)             | `.size func, . - func`         |
| Align                  | `align 16`                   | `.align 4` (log2 em ARM, bytes em RV) |
| Byte constante         | `db 0x63, 0x7c`              | `.byte 0x63, 0x7c`            |
| Word constante (32b)   | `dd 0x428a2f98`              | `.word 0x428a2f98`             |
| Quadword constante     | `dq 0xcbf29ce484222325`      | `.quad 0xcbf29ce484222325`    |
| String                 | `db '0123456789abcdef'`      | `.ascii "0123456789abcdef"`    |
| NX stack               | `section .note.GNU-stack noalloc noexec nowrite progbits` | (automatico no GAS) |
| Definir constante      | `%define FNV_PRIME 0x01b3`   | `.equ FNV_PRIME, 0x01b3` ou `li` inline |

---

## Arquivos de Referencia do Projeto

Mapa dos arquivos por categoria:

**Toolkit basico (escalar, 3 archs):**
- `src/fnv1a/fnv1a_{x86_64,aarch64,rv64}.*` -- hash FNV-1a
- `src/hex/hex_{x86_64,aarch64,rv64}.*` -- hex encode/decode
- `src/base64/base64_{x86_64,aarch64,rv64}.*` -- base64 encode/decode
- `src/crc32/crc32_{x86_64,aarch64,rv64}.*` -- CRC-32
- `src/xor_cipher/xor_cipher_{x86_64,aarch64,rv64}.*` -- XOR cipher

**SIMD (x86_64 SSE2/AVX2 + AArch64 NEON):**
- `src/hex/hex_x86_64_simd.asm`, `hex_x86_64_avx2.asm` -- hex encode SIMD
- `src/hex/hex_aarch64_simd.s` -- hex encode NEON
- `src/xor_cipher/xor_cipher_x86_64_simd.asm`, `*_avx2.asm` -- XOR cipher SIMD
- `src/xor_cipher/xor_cipher_aarch64_simd.s` -- XOR cipher NEON
- `src/crc32/crc32_x86_64_simd.asm`, `crc32_aarch64_simd.s` -- CRC-32 SIMD

**Crypto HW (AES-NI, SHA-NI, ARMv8 Crypto):**
- `src/aes/aes_{x86_64,aarch64,rv64}.*` -- AES-128 (HW + software)
- `src/sha256/sha256_{x86_64,aarch64,rv64}.*` -- SHA-256 (HW + software)

**Constant-time primitivas:**
- `src/ct/ct_{x86_64,aarch64,rv64}.*` -- 6 primitivas CT (select, eq, lookup, etc.)

**ML primitivas (INT8):**
- `src/ml/dot_{x86_64,aarch64,rv64}.*` -- dot product
- `src/ml/gemm_{x86_64,aarch64,rv64}.*` -- matrix multiply
- `src/ml/relu_{x86_64,aarch64,rv64}.*` -- ReLU activation

**CPU detection:**
- `src/cpudetect/cpudetect_{x86_64,aarch64,rv64}.*` -- feature flags

**Headers C (interface):**
- `include/toolkit.h` -- funcoes do toolkit basico + SIMD
- `include/crypto_hw.h` -- AES + SHA-256
- `include/ct.h` -- primitivas constant-time
- `include/ml.h` -- ML primitivas

**Testes:**
- `tests/test_runner.c` -- testes do toolkit
- `tests/test_crypto_hw.c` -- testes AES/SHA-256
- `tests/test_ct.c` -- testes constant-time
- `tests/test_ml.c` -- testes ML

**Build:**
- `Makefile` -- build multi-arch com auto-detect + QEMU

---

## Dicionario Rapido C -> Assembly

Para quando voce esta lendo codigo C e quer saber o que o compilador gera:

| Padrao C                        | x86_64                   | AArch64                  | RISC-V               |
|---------------------------------|--------------------------|--------------------------|----------------------|
| `for(i=0;i<n;i++)`             | `xor ecx,ecx; .L: ... inc ecx; cmp ecx,edx; jb .L` | `mov w3,#0; .L: ... add w3,w3,#1; cmp w3,w4; b.lt .L` | `li t0,0; .L: ... addi t0,t0,1; blt t0,t1,.L` |
| `if(x) a else b` (branchless)  | `test rdx,rdx; cmovnz rdi,rsi` | `cmp x2,#0; csel x0,x0,x1,eq` | `snez t0,a2; neg t0,t0; xor t1,a0,a1; and t1,t1,t0; xor a0,a0,t1` |
| `memcpy(dst,src,16)`           | `movdqu xmm0,[rsi]; movdqu [rdi],xmm0` | `ld1 {v0.16b},[x1]; st1 {v0.16b},[x0]` | `ld t0,0(a1); ld t1,8(a1); sd t0,0(a0); sd t1,8(a0)` |
| `x & 0xFF`                     | `movzx eax,al` ou `and eax,0xFF` | `and w0,w0,#0xFF` | `andi t0,t0,0xFF` |
| `(uint32_t)x`                  | `mov eax,eax` (zera upper) | `mov w0,w0` (zera upper) | `slli t0,t0,32; srli t0,t0,32` |
| `__builtin_bswap32(x)`         | `bswap eax`              | `rev32 v0.16b,v0.16b` (SIMD) ou `rev w0,w0` | `lbu` byte-by-byte (sem instrucao nativa no RV64I) |

---

> **Ultima atualizacao:** baseado no estado do projeto studyASM com
> 40/40 testes passando em x86_64, AArch64 e RISC-V 64 via QEMU.
