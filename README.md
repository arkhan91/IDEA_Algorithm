# IDEA SystemVerilog Core

This repository implements the IDEA (International Data Encryption Algorithm)
64-bit block-cipher encryption core as synthesizable, combinational
SystemVerilog.

The synthesizable and tested implementation is in
[`src/systemverilog`](src/systemverilog).

## Features

- 128-bit IDEA master key
- 64-bit plaintext and ciphertext
- Eight IDEA rounds and the final output transformation
- Division-free multiplication modulo `65537`
- Generated 52-word encryption subkey schedule
- Combinational, clock-independent core
- Reusable SystemVerilog primitive, round, and transform modules
- Verilator lint plus a C++ self-checking testbench

## Quick start

From the repository root, run:

```bash
make test
```

Successful output ends with:

```text
PASS: 2016 IDEA vectors matched the reference model
```

See the [step-by-step guide](docs/VERILATOR_GUIDE.md) for prerequisites,
individual lint/build/run commands, testbench details, and troubleshooting.

## Top-level interface

The top level is `Idea` in
[`Idea.sv`](src/systemverilog/Idea.sv):

| Port | Direction | Width | Meaning |
|---|---:|---:|---|
| `a` | input | 128 | Master encryption key |
| `x1` | input | 16 | Plaintext word, bits 63:48 |
| `x2` | input | 16 | Plaintext word, bits 47:32 |
| `x3` | input | 16 | Plaintext word, bits 31:16 |
| `x4` | input | 16 | Plaintext word, bits 15:0 |
| `y1` | output | 16 | Ciphertext word, bits 63:48 |
| `y2` | output | 16 | Ciphertext word, bits 47:32 |
| `y3` | output | 16 | Ciphertext word, bits 31:16 |
| `y4` | output | 16 | Ciphertext word, bits 15:0 |

This implementation performs IDEA encryption. IDEA decryption requires
inverse/additive-inverse subkeys and inverse round ordering; it is not the
same operation as reusing the encryption key directly.

## Project layout

```text
src/
  systemverilog/     SystemVerilog implementation
sim/
  tb_idea.cpp         Verilator C++ self-checking testbench
docs/
  VERILATOR_GUIDE.md  Build, test, and architecture guide
Makefile              Reproducible lint/build/run commands
```
