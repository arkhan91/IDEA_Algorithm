"""Tkinter client for the IDEA FPGA UART interface."""

from __future__ import annotations

import queue
import threading
import time
import tkinter as tk
from tkinter import messagebox, ttk


STANDARD_KEY = "00010002000300040005000600070008"
STANDARD_PLAINTEXT = "0000000100020003"
FRAME_SIZE = 24
RESPONSE_SIZE = 8


def multiply(left: int, right: int) -> int:
    left_value = 0x10000 if left == 0 else left
    right_value = 0x10000 if right == 0 else right
    return ((left_value * right_value) % 0x10001) & 0xFFFF


def expand_key(key: int) -> list[int]:
    subkeys: list[int] = []
    working_key = key
    while len(subkeys) < 52:
        for word in range(8):
            if len(subkeys) == 52:
                break
            subkeys.append((working_key >> (112 - 16 * word)) & 0xFFFF)
        working_key = ((working_key << 25) | (working_key >> 103)) & 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF
    return subkeys


def encrypt_block(key: int, plaintext: int) -> int:
    subkeys = expand_key(key)
    words = [(plaintext >> shift) & 0xFFFF for shift in (48, 32, 16, 0)]

    for round_index in range(8):
        base = round_index * 6
        value_a = multiply(words[0], subkeys[base])
        value_b = (words[1] + subkeys[base + 1]) & 0xFFFF
        value_c = (words[2] + subkeys[base + 2]) & 0xFFFF
        value_d = multiply(words[3], subkeys[base + 3])
        value_e = value_a ^ value_c
        value_f = value_b ^ value_d
        value_g = multiply(value_e, subkeys[base + 4])
        partial = (value_f + value_g) & 0xFFFF
        value_h = multiply(partial, subkeys[base + 5])
        value_i = (value_g + value_h) & 0xFFFF
        words = [
            value_a ^ value_h,
            value_c ^ value_h,
            value_b ^ value_i,
            value_d ^ value_i,
        ]

    output = [
        multiply(words[0], subkeys[48]),
        (words[2] + subkeys[49]) & 0xFFFF,
        (words[1] + subkeys[50]) & 0xFFFF,
        multiply(words[3], subkeys[51]),
    ]
    return (
        (output[0] << 48)
        | (output[1] << 32)
        | (output[2] << 16)
        | output[3]
    )


def parse_hex(value: str, byte_count: int, label: str) -> bytes:
    cleaned = value.strip().replace(" ", "").removeprefix("0x")
    if len(cleaned) != byte_count * 2:
        raise ValueError(f"{label} must contain exactly {byte_count * 2} hexadecimal digits")
    try:
        return bytes.fromhex(cleaned)
    except ValueError as error:
        raise ValueError(f"{label} contains a non-hexadecimal character") from error


def verify_exchange(request: bytes, actual: bytes, expected: bytes) -> tuple[bool, str]:
    if len(request) != FRAME_SIZE:
        return False, f"TX length {len(request)} != {FRAME_SIZE}"
    if len(actual) != RESPONSE_SIZE:
        return False, f"RX length {len(actual)} != {RESPONSE_SIZE}"
    if actual != expected:
        return False, (
            f"FAIL: TX[0]={request[0]:02X}, RX[0]={actual[0]:02X}; "
            f"expected={expected.hex().upper()}, received={actual.hex().upper()}"
        )
    return True, (
        f"PASS: TX[0]={request[0]:02X}, RX[0]={actual[0]:02X}; "
        f"RX 8 bytes={actual.hex().upper()}"
    )


class IdeaGui:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title("IDEA FPGA Verifier")
        self.root.resizable(False, False)
        self.events: queue.Queue[tuple[str, object]] = queue.Queue()

        frame = ttk.Frame(root, padding=14)
        frame.grid(row=0, column=0, sticky="nsew")

        self.port = tk.StringVar(value="")
        self.port_options: list[str] = []
        self.baud_rate = tk.StringVar(value="57600")
        self.plaintext = tk.StringVar(value=STANDARD_PLAINTEXT)
        self.key = tk.StringVar(value=STANDARD_KEY)
        self.expected = tk.StringVar()
        self.received = tk.StringVar()
        self.status = tk.StringVar(value="Ready")
        self.timeout = tk.StringVar(value="3.0")

        ttk.Label(frame, text="Serial port").grid(
            row=0, column=0, sticky="w", padx=(0, 10), pady=2
        )
        self.port_combo = ttk.Combobox(
            frame, textvariable=self.port, values=[], width=30, state="normal"
        )
        self.port_combo.grid(row=0, column=1, sticky="ew", pady=2)
        ttk.Button(frame, text="Refresh", command=self._refresh_ports).grid(
            row=0, column=2, padx=(6, 0), pady=2
        )
        ttk.Label(frame, text="Baud rate").grid(
            row=1, column=0, sticky="w", padx=(0, 10), pady=2
        )
        ttk.Combobox(
            frame,
            textvariable=self.baud_rate,
            values=["57600", "115200", "9600"],
            width=12,
            state="readonly",
        ).grid(row=1, column=1, sticky="ew", pady=2)
        self._add_entry(frame, 2, "Timeout (s)", self.timeout, width=14)
        self._add_entry(frame, 3, "Plaintext (64 bit)", self.plaintext, width=36)
        self._add_entry(frame, 4, "Key (128 bit)", self.key, width=36)
        self._add_entry(frame, 5, "Expected ciphertext", self.expected, width=36, readonly=True)
        self._add_entry(frame, 6, "Received ciphertext", self.received, width=36, readonly=True)

        self.send_button = ttk.Button(frame, text="Send and verify", command=self.send)
        self.send_button.grid(row=7, column=0, columnspan=2, sticky="ew", pady=(10, 4))
        self.echo_button = ttk.Button(
            frame, text="J9 echo test", command=self.echo_test
        )
        self.echo_button.grid(row=7, column=2, padx=(6, 0), pady=(10, 4))
        ttk.Label(frame, textvariable=self.status, wraplength=410).grid(
            row=8, column=0, columnspan=2, sticky="w"
        )
        ttk.Label(frame, text="Communication log").grid(
            row=9, column=0, columnspan=2, sticky="w", pady=(8, 2)
        )
        log_frame = ttk.Frame(frame)
        log_frame.grid(row=10, column=0, columnspan=3, sticky="nsew")
        self.log = tk.Text(log_frame, width=54, height=8, state="disabled", wrap="word")
        log_scrollbar = ttk.Scrollbar(log_frame, orient="vertical", command=self.log.yview)
        self.log.configure(yscrollcommand=log_scrollbar.set)
        self.log.grid(row=0, column=0, sticky="nsew")
        log_scrollbar.grid(row=0, column=1, sticky="ns")
        log_frame.grid_columnconfigure(0, weight=1)

        self.plaintext.trace_add("write", self._update_expected)
        self.key.trace_add("write", self._update_expected)
        self._update_expected()
        self._refresh_ports()
        self.root.after(50, self._process_events)

    def _refresh_ports(self) -> None:
        try:
            import serial.tools.list_ports
        except ImportError:
            self.status.set("pyserial is not installed.")
            return

        detected = list(serial.tools.list_ports.comports())
        options = [port.device for port in detected]
        labels = [f"{port.device} - {port.description}" for port in detected]
        self.port_options = options
        self.port_combo.configure(values=labels)

        if self.port.get():
            selected = self.port.get()
            if " - " in selected:
                selected = selected.split(" - ", 1)[0]
        elif "COM4" in options:
            selected = "COM4"
        elif options:
            selected = options[0]
        else:
            selected = ""

        self.port.set(selected)
        if not options:
            self.status.set("No serial ports detected. Connect the USB-UART adapter and refresh.")
            self.events.put(("log", "No serial ports detected"))
        elif selected:
            self.status.set(f"Ready on {selected}.")
            self.events.put(("log", f"Detected {selected}; ready for serial communication"))

    def _selected_port(self) -> str:
        selected = self.port.get().strip()
        return selected.split(" - ", 1)[0] if " - " in selected else selected

    @staticmethod
    def _add_entry(
        parent: ttk.Frame,
        row: int,
        label: str,
        variable: tk.StringVar,
        width: int,
        readonly: bool = False,
    ) -> None:
        ttk.Label(parent, text=label).grid(row=row, column=0, sticky="w", padx=(0, 10), pady=2)
        state = "readonly" if readonly else "normal"
        ttk.Entry(parent, textvariable=variable, width=width, state=state).grid(
            row=row, column=1, sticky="ew", pady=2
        )

    def _update_expected(self, *_: object) -> None:
        try:
            plaintext = parse_hex(self.plaintext.get(), 8, "Plaintext")
            key = parse_hex(self.key.get(), 16, "Key")
            result = encrypt_block(int.from_bytes(key, "big"), int.from_bytes(plaintext, "big"))
            self.expected.set(f"{result:016X}")
        except ValueError:
            self.expected.set("")

    def send(self) -> None:
        try:
            plaintext = parse_hex(self.plaintext.get(), 8, "Plaintext")
            key = parse_hex(self.key.get(), 16, "Key")
            baud_rate = int(self.baud_rate.get())
            timeout = float(self.timeout.get())
            if baud_rate <= 0 or timeout <= 0:
                raise ValueError("Baud rate and timeout must be positive")
        except ValueError as error:
            messagebox.showerror("Invalid input", str(error))
            return

        self.received.set("")
        self.status.set("Sending 24-byte frame...")
        self.send_button.configure(state="disabled")
        request = plaintext + key
        expected = encrypt_block(
            int.from_bytes(key, "big"), int.from_bytes(plaintext, "big")
        ).to_bytes(8, "big")
        selected_port = self._selected_port()
        self.events.put(("log", f"Opening {selected_port} at {baud_rate} baud"))
        self.events.put(("log", f"TX 24 bytes: {request.hex().upper()}"))
        self.events.put(("log", f"TX[0] test byte: {request[0]:02X}"))

        worker = threading.Thread(
            target=self._exchange,
            args=(selected_port, baud_rate, timeout, request, expected),
            daemon=True,
        )
        worker.start()

    def echo_test(self) -> None:
        try:
            baud_rate = int(self.baud_rate.get())
            timeout = float(self.timeout.get())
            if baud_rate <= 0 or timeout <= 0:
                raise ValueError("Baud rate and timeout must be positive")
        except ValueError as error:
            messagebox.showerror("Invalid input", str(error))
            return

        selected_port = self._selected_port()
        if not selected_port:
            messagebox.showerror("Serial port", "Select a serial port first")
            return

        self.status.set("Testing J9 echo...")
        self.send_button.configure(state="disabled")
        self.echo_button.configure(state="disabled")
        self.events.put(("log", f"J9 echo test: opening {selected_port} at {baud_rate} baud"))
        worker = threading.Thread(
            target=self._echo_exchange,
            args=(selected_port, baud_rate, timeout),
            daemon=True,
        )
        worker.start()

    def _echo_exchange(self, port: str, baud_rate: int, timeout: float) -> None:
        try:
            import serial
        except ImportError:
            self.events.put(("error", "pyserial is not installed"))
            return

        test_byte = bytes([0x5A])
        try:
            with serial.Serial(
                port=port,
                baudrate=baud_rate,
                timeout=timeout,
                bytesize=8,
                exclusive=True,
            ) as uart:
                uart.reset_input_buffer()
                uart.reset_output_buffer()
                written = uart.write(test_byte)
                self.events.put(("log", f"J9 echo TX 1 byte: 5A ({written} written)"))
                response = uart.read(1)
                if response == test_byte:
                    self.events.put(("log", "PASS: J9 echo RX 1 byte: 5A"))
                    self.events.put(("echo_result", "PASS"))
                elif response:
                    self.events.put(
                        ("log", f"FAIL: J9 echo expected 5A, received {response.hex().upper()}")
                    )
                    self.events.put(("echo_result", "FAIL"))
                else:
                    self.events.put(
                        ("log", "FAIL: J9 echo received 0 bytes; check J9 JE1/JE2, ground, and echo bitstream")
                    )
                    self.events.put(("echo_result", "TIMEOUT"))
        except PermissionError:
            self.events.put(
                ("error", f"COM port is in use: {port}. Close other serial applications.")
            )
        except (OSError, ValueError, RuntimeError) as error:
            self.events.put(("log", f"J9 echo ERROR: {error}"))
            self.events.put(("error", str(error)))

    def _exchange(
        self,
        port: str,
        baud_rate: int,
        timeout: float,
        request: bytes,
        expected: bytes,
    ) -> None:
        try:
            import serial
        except ImportError:
            self.events.put(
                ("error", "pyserial is not installed. Run: python -m pip install pyserial")
            )
            return

        try:
            with serial.Serial(
                port=port,
                baudrate=baud_rate,
                timeout=timeout,
                bytesize=8,
                exclusive=True,
            ) as uart:
                uart.reset_input_buffer()
                uart.reset_output_buffer()
                written = uart.write(request)
                if written != FRAME_SIZE:
                    raise RuntimeError(f"UART accepted {written} of {FRAME_SIZE} bytes")
                self.events.put(("log", f"UART write accepted {written} bytes"))
                response = bytearray()
                deadline = time.monotonic() + timeout
                while len(response) < RESPONSE_SIZE and time.monotonic() < deadline:
                    response.extend(uart.read(RESPONSE_SIZE - len(response)))
                    if response:
                        self.events.put(("log", f"RX partial: {bytes(response).hex().upper()}"))
                        if len(response) >= 1:
                            self.events.put(
                                ("log", f"RX[0] received byte: {response[0]:02X}")
                            )
                if len(response) != RESPONSE_SIZE:
                    self.events.put(
                        (
                            "log",
                            "No/short response: reprogram the latest "
                            "idea_zybo_top.bit, verify J9 JE1/JE2 wiring, "
                            "57600 baud, ground, 3.3 V levels, and reset",
                        )
                    )
                    raise TimeoutError(
                        f"Received {len(response)} of {RESPONSE_SIZE} ciphertext bytes"
                    )
                response_bytes = bytes(response)
                verified, verification_log = verify_exchange(request, response_bytes, expected)
                self.events.put(("log", f"RX 8 bytes: {response_bytes.hex().upper()}"))
                self.events.put(("log", verification_log))
                self.events.put(("result", (bytes(response), expected)))
        except PermissionError as error:
            message = (
                f"COM port is in use or blocked: {port}. "
                "Close Vivado/serial terminals, other IDEA GUI instances, "
                "and any COM4 terminal; then refresh and retry."
            )
            self.events.put(("log", f"ERROR: {message}"))
            self.events.put(("error", message))
        except (OSError, ValueError, RuntimeError, TimeoutError) as error:
            self.events.put(("log", f"ERROR: {error}"))
            self.events.put(("error", str(error)))

    def _append_log(self, message: object) -> None:
        timestamp = time.strftime("%H:%M:%S")
        self.log.configure(state="normal")
        self.log.insert("end", f"[{timestamp}] {message}\n")
        self.log.see("end")
        self.log.configure(state="disabled")

    def _process_events(self) -> None:
        try:
            while True:
                event, value = self.events.get_nowait()
                if event == "log":
                    self._append_log(value)
                elif event == "echo_result":
                    if value == "PASS":
                        self.status.set("PASS: J9 UART echo returned 5A.")
                    elif value == "FAIL":
                        self.status.set("FAIL: J9 UART echo returned an unexpected byte.")
                    else:
                        self.status.set("FAIL: J9 UART echo received 0 bytes.")
                    self.send_button.configure(state="normal")
                    self.echo_button.configure(state="normal")
                elif event == "result":
                    actual, expected = value
                    self.received.set(actual.hex().upper())
                    if actual == expected:
                        self.status.set("PASS: FPGA ciphertext matches the software IDEA model.")
                    else:
                        self.status.set(
                            f"FAIL: expected {expected.hex().upper()}, received {actual.hex().upper()}."
                        )
                else:
                    self.status.set(f"Error: {value}")
                self.send_button.configure(state="normal")
                self.echo_button.configure(state="normal")
        except queue.Empty:
            pass
        self.root.after(50, self._process_events)


def main() -> None:
    root = tk.Tk()
    IdeaGui(root)
    root.mainloop()


if __name__ == "__main__":
    main()
