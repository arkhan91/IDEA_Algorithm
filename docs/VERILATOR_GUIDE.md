# IDEA SystemVerilog Verification Guide

## 1. Design overview

The SystemVerilog design follows the IDEA encryption data path:

1. Split the 64-bit input block into four 16-bit words.
2. Rotate the 128-bit master key left by 25 bits after every eight generated
   subkeys.
3. Apply eight rounds.
4. Use the final four subkeys in the output transformation.
5. Concatenate `y1`, `y2`, `y3`, and `y4` to form the 64-bit ciphertext.

The core is combinational. No reset or clock is required; after the inputs are
stable, outputs settle through the complete round chain.

## 2. Prerequisites

Install Verilator, a C++ compiler, and Make using the package manager for
your operating system. For example, on a Debian-based system:

```bash
sudo apt update
sudo apt install -y verilator build-essential make
```

Verify the tools:

```bash
verilator --version
g++ --version
make --version
```

The checked verification flow uses Verilator 5.x. Older packaged versions may
work, but keeping Verilator current avoids differences in SystemVerilog
language and warning behavior.

## 3. Enter the checkout

Open a terminal in the repository root:

```bash
cd path/to/IDEA_Algorithm
```

All remaining commands are run from this directory.

## 4. Lint the SystemVerilog

```bash
make lint
```

This runs Verilator with `-Wall` and treats warnings as errors. It checks the
complete `Idea` hierarchy:

- `idea_pkg`: optimized add, XOR, and multiply functions
- `keygenerator`: 52-word key schedule
- `idea_round`: one IDEA round
- `idea_transform`: final transformation
- `Idea`: top-level generated eight-round data path

## 5. Build the Verilator model and testbench

```bash
make build
```

Verilator generates C++ model files under `build/verilator` and links the
self-checking testbench from `sim/tb_idea.cpp`.

To rerun from a clean output directory:

```bash
make clean
make build
```

## 6. Run the simulation

```bash
make run
```

Or perform lint, build, and simulation in one command:

```bash
make test
```

Expected result:

```text
PASS: 2016 IDEA vectors matched the reference model
```

A mismatch prints the key, plaintext, expected ciphertext, and DUT
ciphertext, then exits with a nonzero status.

## 7. What the testbench verifies

`sim/tb_idea.cpp` contains an independent software model. It checks:

1. A known IDEA encryption vector:
   - Key: `00010002000300040005000600070008`
   - Plaintext: `0000000100020003`
   - Ciphertext: `11fbed2b01986de5`
2. Zero and all-one keys with zero, all-one, alternating, and boundary-valued
   plaintext words.
3. 2,000 deterministic pseudo-random key/plaintext pairs.

The reference model intentionally uses modulo division (`% 65537`) for IDEA
multiplication. The RTL uses a division-free reduction. Matching these two
implementations exercises the optimized arithmetic independently.

## 8. Optimize or change the RTL safely

### Multiplication

`idea_multiply` maps a 16-bit zero input to `65536`, matching IDEA's
multiplicative group. It computes a 17-by-17-bit product and uses:

```text
(low - high) modulo 65537
```

where `low` is the lower 16 product bits and `high` is the upper product.
This avoids a general divider while preserving the zero representation and
modulus behavior.

When changing multiplication:

- Test both zero inputs against their `65536` semantics.
- Keep the product width at 33 bits.
- Ensure a mathematical result of `65536` is encoded as 16-bit `0000`.
- Run the randomized and known-answer suite, not only hand-selected cases.

### Key schedule

The key generator produces each 16-bit subkey in big-endian word order, then
rotates the complete 128-bit working key left by 25 before collecting the
next group. Do not reorder individual words or rotate in 16-bit increments.

## IDEA encryption and decryption reference

### Encryption

Use the 52 generated subkeys in the following order:

1. Eight rounds use subkeys `Z1..Z48`. Each round computes:
   `A=X1*Z1`, `B=X2+Z2`, `C=X3+Z3`, `D=X4*Z4`,
   `E=A^C`, `F=B^D`, `G=E*Z5`, `H=(F+G)*Z6`,
   and `I=G+H`.
2. The round output is `(A^H, C^H, B^I, D^I)`.
3. The final transform uses `Z49..Z52`:
   `(X1*Z49, X3+Z50, X2+Z51, X4*Z52)`.

Here `*` means multiplication modulo `65537`, `+` means addition modulo
`65536`, and `^` means XOR. The 16-bit value `0x0000` represents `65536`
for multiplicative operations.

### Decryption

Decryption is not the inverse of the master-key schedule by itself. It requires
derived decryption subkeys and reversed encryption rounds:

```text
multiplicative inverse modulo 65537:
    Z49^-1, Z52^-1

additive inverse modulo 65536:
    -Z50, -Z51
```

All remaining round subkeys require their corresponding multiplicative or
additive inverses and must be ordered from the final round back to the first.
The output transform and round swap rules must also be reversed.

The repository currently provides encryption only. Before adding a decryption
module, create independent known-answer tests that cover:

- Multiplicative zero (`0` as `65536`) and general inverses.
- Additive zero and `65536` modular boundaries.
- Decryption of the standard vector back to `0000000100020003`.
- Random encrypt-then-decrypt round trips.
- Pipelined and UART interfaces, if decryption is exposed through hardware.

### Round data path

The generate block in `Idea.sv` instantiates eight identical rounds and avoids
duplicated round interconnect and subkey slice declarations.
The final transform intentionally swaps the second and third addition inputs
as required by IDEA, producing output order `(x1*z1, x3+z2, x2+z3, x4*z4)`.

## 9. Synthesis considerations

The default design is a long combinational path through eight multipliers.
For an FPGA or ASIC implementation, options include:

1. Insert registers between rounds for an eight-stage pipeline.
2. Time-multiplex one round and add a counter/key-schedule controller.
3. Preserve the combinational interface for a small functional reference but
   not for a high-frequency target.

These are implementation trade-offs, so no clock, enable, or pipeline registers
are included in the combinational implementation.

For an FPGA pin interface, instantiate `idea_fpga_uart` instead of connecting
the 128-bit key bus to pins. It reuses the key schedule and round modules and
presents only UART receive/transmit pins. The parameter defaults assume a
100 MHz clock and 57600 baud:

```systemverilog
idea_fpga_uart #(
    .CLOCK_FREQUENCY_HZ(100_000_000),
    .BAUD_RATE(57_600)
) implementation (
    .clk(clk),
    .rst_n(rst_n),
    .uart_rx_in(uart_rx_in),
    .uart_tx_out(uart_tx_out),
    .busy(busy)
);
```

The standalone IDEA core also provides `Idea_pipelined`, which registers the
output of each of the eight IDEA rounds. The Zybo byte interface uses this
eight-stage pipeline and holds the complete transaction until the pipeline
produces the ciphertext.
The transfer has no command byte or frame marker. Send eight plaintext bytes
followed by sixteen key bytes, all most-significant byte first. After the
twenty-fourth byte, the FPGA returns eight ciphertext bytes in the same
big-endian order. Wait for the complete response before sending another frame.

For the Digilent Zybo with an XC7Z010-1CLG400C, instantiate
`idea_zybo_top`. It fixes the UART timing to the board's 125 MHz PL oscillator.
The supplied [`zybo_idea.xdc`](../constraints/zybo_idea.xdc) uses clock
pin `L16`, button `BTN0`, LED0, and 3.3 V Pmod JE UART pins. The onboard Zybo
USB-UART is connected to the Zynq PS MIO, so a PL-only implementation uses an
external USB-UART adapter on Pmod JE.

The same physical USB cable normally enumerates both Digilent JTAG and a
`USB Serial Port (COMx)`. That COM port alone does not imply a direct connection
to the PL UART: the bytes terminate at PS UART pins on MIO. A design using that
COM port requires a PS application (and an AXI/EMIO data path) to pass bytes to
the PL IDEA block. The Zybo GUI protocol remains 8N1 at 57600 baud.

Create the device-correct Vivado project and bitstream with:

```text
vivado -mode batch -source scripts/build_zybo.tcl
```

The script selects part `xc7z010clg400-1` and writes
`build/vivado_zybo/idea_zybo.runs/impl_1/idea_zybo_top.bit`.
For complete board programming, USB-UART wiring, COM-port selection, GUI
operation, and troubleshooting, follow
[ZYBO_FPGA_GUI_GUIDE.md](ZYBO_FPGA_GUI_GUIDE.md).

## 10. Module and naming compatibility

The RTL provides reusable modules named `mulop`, `addop`, `xorop`, `round`,
`trafo`, `Idea`, `idea_byte_interface`, `uart_rx`, `uart_tx`, and
`idea_fpga_uart`, and `idea_zybo_top`.

## 11. Troubleshooting

### `verilator: command not found`

Install Verilator with the package manager for your operating system. For
example, on a Debian-based system:

```bash
sudo apt install -y verilator
```

### `make: command not found`

```bash
sudo apt install -y make
```

### `Can't write file`

Recreate the generated output directory:

```bash
make clean
make build
```

The Makefile creates the nested `build/verilator` directory before invoking
Verilator so the generated output path always exists.

### A known-answer test fails

Run lint first and inspect the printed words:

```bash
make clean test
```

The key, plaintext, and ciphertext are displayed in IDEA's big-endian
16-bit-word order. Verify that a C++ caller maps the four generated 32-bit
`a` words in the correct order.
