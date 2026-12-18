# Zybo FPGA and GUI Guide

This guide covers the IDEA UART design on an original Digilent Zybo using the
`XC7Z010-1CLG400C` device. It does not cover the Zybo Z7.

## 1. Hardware configuration

The repository's Zybo wrapper uses:

| Function | Zybo resource | FPGA package pin |
|---|---|---|
| 125 MHz board oscillator | System clock | `L16` |
| Active-high reset | BTN0 | `R18` |
| UART receive | J9 / Pmod JE1 | `V12` |
| UART transmit | J9 / Pmod JE2 | `W16` |
| Busy indication | LED0 | `M14` |

All external signals are 3.3 V LVCMOS. The pin assignments are in
[`zybo_idea.xdc`](../constraints/zybo_idea.xdc).

## 2. USB cable and COM port

The Zybo programming USB cable normally provides both:

- Digilent JTAG, used by Vivado to program the FPGA.
- A USB serial port, shown in Windows as `USB Serial Port (COMx)`.

However, the onboard serial port is connected to the Zynq Processing System
(PS) MIO UART. It is not connected directly to programmable logic (PL) pins.
The current IDEA implementation is a PL-only UART design, so sending to the
onboard serial COM port will not reach the IDEA core.

To make the programming cable's COM port communicate with this IDEA core, a
Vitis PS application and an AXI or EMIO interface are additionally required.
The current bitstream does not include that software/bridge.

## 3. UART adapter wiring

For the PL-only bitstream, connect a separate **3.3 V USB-UART adapter** to
J9 (Pmod JE):

```text
USB-UART TX  -> Zybo J9 JE1 / V12
USB-UART RX  <- Zybo J9 JE2 / W16
USB-UART GND -> Zybo J9 Pmod GND
```

Use a 3.3 V TTL adapter. Do not connect an RS-232-level adapter directly to the
Pmod header.

## 4. Build the FPGA bitstream

From the repository root in a Vivado-enabled terminal, run:

```text
vivado -mode batch -source scripts/build_zybo.tcl
```

The script:

1. Selects part `xc7z010clg400-1`.
2. Adds the IDEA SystemVerilog sources.
3. Uses `idea_zybo_top` as the top-level module.
4. Applies the Zybo constraints.
5. Runs implementation and writes the bitstream.

`Idea.sv` is deliberately excluded from this Vivado build. It is the standalone
combinational reference core with 256 external ports, while the FPGA design
uses the byte/round interface and has only the five ports constrained in
`idea_zybo_top`.

Output:

```text
build/vivado_zybo/idea_zybo.runs/impl_1/idea_zybo_top.bit
```

## 5. Program the Zybo

1. Connect the Zybo USB programming cable.
2. Set the board's boot/programming configuration for JTAG as documented for
   the board.
3. Open Vivado Hardware Manager.
4. Open the hardware target and connect to the Digilent cable.
5. Program the device with `idea_zybo_top.bit`.
6. Confirm that LED0 turns off after reset and illuminates while a response is
   being transmitted.

The generated `.bit` file programs the FPGA through JTAG. Programming and the
IDEA serial interface remain separate USB functions.

## 6. Find the Windows COM port

Keep the board and USB-UART adapter connected, then:

1. Open **Device Manager**.
2. Expand **Ports (COM & LPT)**.
3. Locate the adapter's `USB Serial Port (COMx)` entry.
4. Use the GUI's Serial port dropdown or select `COM4` when it is detected.
   Click **Refresh** after plugging in or reconnecting the adapter.
5. Close Vivado terminals or other serial programs that may own the port.

If both the Zybo cable and an external adapter are connected, unplug the
adapter once and observe which COM port disappears to identify it.

Serial settings:

| Setting | Value |
|---|---:|
| Baud rate | 57600 |
| Data bits | 8 |
| Parity | None |
| Stop bits | 1 |
| Flow control | None |

## 7. Run the Python GUI

Install the dependency:

```text
python -m pip install -r requirements.txt
```

Launch:

```text
python tools/idea_gui.py
```

Enter:

- The external USB-UART adapter's `COMx`.
- Baud rate `57600`.
- A 16-digit hexadecimal plaintext.
- A 32-digit hexadecimal key.

The default known-answer test uses:

```text
Plaintext: 0000000100020003
Key:       00010002000300040005000600070008
Expected:  11FBED2B01986DE5
```

Click **Send and verify**. The GUI transmits the plaintext followed by the key
as 24 bytes, reads eight response bytes, calculates the expected IDEA result,
and reports either a match or an exact mismatch.

## 8. Wire protocol

One complete request is:

```text
plain[63:56] ... plain[7:0] key[127:120] ... key[7:0]
```

One complete response is:

```text
cipher[63:56] ... cipher[7:0]
```

The protocol is fixed-length and has no command byte:

- PC transmits 24 bytes.
- FPGA computes the IDEA result.
- FPGA transmits 8 bytes.
- A new request may be sent after the response completes.

## 8A. Encryption and decryption behavior

The Zybo and Python GUI currently implement IDEA encryption only:

- Plaintext: 64-bit big-endian value.
- Master key: 128-bit big-endian value.
- Ciphertext: 64-bit big-endian value.
- UART request: 8 plaintext bytes followed by 16 key bytes.
- UART response: 8 ciphertext bytes.

The FPGA derives the 52 encryption subkeys and performs eight rounds plus the
final output transform. It does not accept a separate decrypt command.

For IDEA decryption, the 128-bit master key must first be used to derive
decryption subkeys containing multiplicative and additive inverses in reverse
round order. The final and round subkey transforms differ from encryption.
Because this repository does not yet implement those derived subkeys, a
ciphertext frame sent to the current FPGA is not a decryption request.

Add decryption only after testing:

- Every multiplicative inverse modulo `65537`.
- Every additive inverse modulo `65536`.
- Standard encrypted-vector round trips.
- Random plaintext/key/ciphertext round trips.
- UART protocol behavior for both successful and malformed frames.

## 9. Troubleshooting

### GUI reports timeout

- Confirm the selected COM port belongs to the external USB-UART adapter.
- In the GUI, click **Refresh** and select `COM4` if that is the detected FTDI
  USB-UART port.
- Confirm adapter TX is connected to JE1 and adapter RX to JE2.
- Reprogram `build/vivado_zybo/idea_zybo.runs/impl_1/idea_zybo_top.bit`;
  24 transmitted bytes prove the PC/COM/adapter receive path, but not that the
  latest pipeline bitstream is running.
- Confirm the adapter and Zybo share ground.
- Confirm the adapter is 3.3 V.
- Close other serial applications.
- Press BTN0 to reset the FPGA and retry.
- Confirm the programmed FPGA uses the 125 MHz Zybo top level.

### GUI returns incorrect ciphertext

- Verify all 16 plaintext and 32 key digits.
- Confirm hexadecimal values are entered without omitted leading zeroes.
- Program the latest bitstream again.
- Test the documented known-answer vector first.

### Programming works but no COM port appears

This is separate from FPGA loading. Check the USB-UART adapter driver or the
Zybo USB serial driver. Programming success through JTAG does not guarantee
that the desired serial port is installed or selected.

### Only the Zybo cable COM port is present

That port reaches PS MIO, not the current PL-only UART. Use an external
Pmod-connected USB-UART adapter, or add the required PS/AXI software path.

### Vivado reports 256 I/O ports or `a_IBUF[...]`

This means Vivado synthesized the reference module `Idea` instead of
`idea_zybo_top`. The `a_IBUF` instances are the 128-bit key input from the
reference module and cannot fit the target package.

Do not run the old project. Regenerate it from the repository root:

```text
vivado -mode batch -source scripts/build_zybo.tcl
```

The updated script deletes the stale generated Vivado project, excludes
`Idea.sv`, and explicitly verifies that `idea_zybo_top` is selected. In a
manually created project, remove `Idea.sv` from Sources, right-click
`idea_zybo_top`, select **Set as Top**, reset synthesis, and rerun
implementation.
