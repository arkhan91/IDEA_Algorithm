# IDEA SystemVerilog Core

This repository implements the IDEA (International Data Encryption Algorithm)
64-bit block-cipher encryption core as synthesizable, combinational
SystemVerilog.

The synthesizable and tested implementation is in
[`src/systemverilog`](src/systemverilog).

## Features

- 128-bit IDEA master key
- 64-bit plaintext and ciphertext
- 8-bit serial loading of plaintext and key
- FPGA UART top level for simple PC-to-board verification
- Python/Tk GUI with an independent IDEA reference implementation
- Eight IDEA rounds and the final output transformation
- Eight-stage registered IDEA round pipeline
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

Run `make test-byte` for the 8-bit transaction interface and `make test-python`
for the software reference model.

Run `make test-pipelined` for the registered eight-round IDEA core and
`make test-zybo-uart` for the full `idea_zybo_top` UART transaction.

See the [step-by-step guide](docs/VERILATOR_GUIDE.md) for prerequisites,
individual lint/build/run commands, testbench details, and troubleshooting.
For board programming, UART wiring, COM-port setup, and GUI operation, see the
[Zybo FPGA and GUI guide](docs/ZYBO_FPGA_GUI_GUIDE.md).

## FPGA UART interface

The FPGA-facing top level is `idea_fpga_uart` in
[`idea_fpga_uart.sv`](src/systemverilog/idea_fpga_uart.sv). Its defaults are
100 MHz and 57600 baud by default; override `CLOCK_FREQUENCY_HZ` and `BAUD_RATE` to match
the target board. The byte wrapper reuses the key schedule and time-multiplexes
one IDEA round per clock instead of exposing or placing all eight combinational
rounds in series. Use a board-level constraint file to connect:

| Port | Meaning |
|---|---|
| `clk` | Board clock matching `CLOCK_FREQUENCY_HZ` |
| `rst_n` | Active-low asynchronous reset |
| `uart_rx_in` | UART receive pin |
| `uart_tx_out` | UART transmit pin |
| `busy` | High while the transaction result is being returned |

### Digilent Zybo / XC7Z010-1CLG400C

[`idea_zybo_top.sv`](src/systemverilog/idea_zybo_top.sv) adapts the interface
to the original Digilent Zybo:

- Zynq device: `xc7z010clg400-1`
- 125 MHz board oscillator on package pin `L16`; divided 31.25 MHz core clock
- Active-high reset on `BTN0` / `R18`
- Busy indication on `LED0` / `M14`
- 3.3 V UART on Pmod `JE1` (FPGA RX) and `JE2` (FPGA TX)

Connect a 3.3 V USB-UART adapter as follows:

```text
adapter TX -> Zybo JE1
adapter RX <- Zybo JE2
adapter GND -> Zybo JE GND
```

The Zybo's onboard USB connection contains both programming/JTAG and a USB
serial interface. The serial interface is connected to the Zynq PS UART on MIO;
it is not directly connected to PL pins in this PL-only design. Windows may
therefore show a COM port for the programming cable, but sending to that COM
port will not reach `idea_zybo_top` without PS software or an EMIO/AXI bridge.
Do not connect RS-232 voltage levels to Pmod; the direct PL configuration uses
a 3.3 V USB-UART interface.

Build the bitstream with Vivado in batch mode:

```text
vivado -mode batch -source scripts/build_zybo.tcl
```

The resulting bitstream is:

```text
build/vivado_zybo/idea_zybo.runs/impl_1/idea_zybo_top.bit
```

Program the FPGA with Vivado Hardware Manager, open the USB-UART adapter in
the GUI, and use the 57600 baud setting.

To identify the COM port on Windows:

1. Keep the Zybo USB programming cable connected.
2. Open **Device Manager > Ports (COM & LPT)**.
3. Find the Digilent/FTDI `USB Serial Port (COMx)` entry. Do not select the
   Digilent JTAG entry.
4. Close any Vivado serial terminal that has the port open.
5. Enter `COMx` in the GUI, use `57600`, and keep 8 data bits, no parity,
   one stop bit, and no flow control.

For the current PL-only bitstream, use the `Pmod JE` adapter described above
and select that adapter's COM port. To use the programming cable's COM port
instead, the design additionally needs a Zynq PS application that reads the
MIO UART and transfers each 24-byte frame to/from the IDEA logic.

One transaction is exactly 24 input bytes followed by 8 output bytes:

```text
PC -> FPGA: plaintext[63:56], ..., plaintext[7:0],
            key[127:120], ..., key[7:0]

FPGA -> PC: ciphertext[63:56], ..., ciphertext[7:0]
```

The UART format is 8 data bits, no parity, and one stop bit (8N1). The core
accepts the next frame only after all eight response bytes have been sent.

## Python GUI verifier

Install the PC-side dependency and launch the GUI with Python:

```bash
python -m pip install -r requirements.txt
python tools/idea_gui.py
```

Alternatively, use `uv` to run the GUI with `pyserial` without installing it
globally:

```bash
uv run --with "pyserial>=3.5,<4" python tools/idea_gui.py
```

The GUI automatically lists Windows COM ports and supports a **Refresh**
button. The currently detected USB-UART adapter is `COM4`; use that port for
the 57600 baud connection. The communication log shows the selected port,
24 transmitted request bytes, partial/full response bytes, and exchange errors
for debugging.

The default key and plaintext are a known IDEA test vector. The GUI computes
the expected ciphertext, sends plaintext and key over the selected serial port,
reads the FPGA response, and reports either a pass or the exact mismatch.

## Top-level interface

The reusable combinational top level is `Idea` in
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
  tb_idea_byte.cpp    8-bit frame interface testbench
tools/
  idea_gui.py         Serial GUI and software reference model
docs/
  VERILATOR_GUIDE.md  Build, test, and architecture guide
Makefile              Reproducible lint/build/run commands
```

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
