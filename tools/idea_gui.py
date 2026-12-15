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


class IdeaGui:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title("IDEA FPGA Verifier")
        self.root.resizable(False, False)
        self.events: queue.Queue[tuple[str, object]] = queue.Queue()

        frame = ttk.Frame(root, padding=14)
        frame.grid(row=0, column=0, sticky="nsew")

        self.port = tk.StringVar(value="COM3")
        self.baud_rate = tk.StringVar(value="115200")
        self.plaintext = tk.StringVar(value=STANDARD_PLAINTEXT)
        self.key = tk.StringVar(value=STANDARD_KEY)
        self.expected = tk.StringVar()
        self.received = tk.StringVar()
        self.status = tk.StringVar(value="Ready")
        self.timeout = tk.StringVar(value="3.0")

        self._add_entry(frame, 0, "Serial port", self.port, width=14)
        self._add_entry(frame, 1, "Baud rate", self.baud_rate, width=14)
        self._add_entry(frame, 2, "Timeout (s)", self.timeout, width=14)
        self._add_entry(frame, 3, "Plaintext (64 bit)", self.plaintext, width=36)
        self._add_entry(frame, 4, "Key (128 bit)", self.key, width=36)
        self._add_entry(frame, 5, "Expected ciphertext", self.expected, width=36, readonly=True)
        self._add_entry(frame, 6, "Received ciphertext", self.received, width=36, readonly=True)

        self.send_button = ttk.Button(frame, text="Send and verify", command=self.send)
        self.send_button.grid(row=7, column=0, columnspan=2, sticky="ew", pady=(10, 4))
        ttk.Label(frame, textvariable=self.status, wraplength=410).grid(
            row=8, column=0, columnspan=2, sticky="w"
        )

        self.plaintext.trace_add("write", self._update_expected)
        self.key.trace_add("write", self._update_expected)
        self._update_expected()
        self.root.after(50, self._process_events)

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

        worker = threading.Thread(
            target=self._exchange,
            args=(self.port.get(), baud_rate, timeout, request, expected),
            daemon=True,
        )
        worker.start()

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
            with serial.Serial(port=port, baudrate=baud_rate, timeout=timeout, bytesize=8) as uart:
                uart.reset_input_buffer()
                uart.reset_output_buffer()
                written = uart.write(request)
                if written != FRAME_SIZE:
                    raise RuntimeError(f"UART accepted {written} of {FRAME_SIZE} bytes")

                response = bytearray()
                deadline = time.monotonic() + timeout
                while len(response) < RESPONSE_SIZE and time.monotonic() < deadline:
                    response.extend(uart.read(RESPONSE_SIZE - len(response)))
                if len(response) != RESPONSE_SIZE:
                    raise TimeoutError(
                        f"Received {len(response)} of {RESPONSE_SIZE} ciphertext bytes"
                    )
                self.events.put(("result", (bytes(response), expected)))
        except (OSError, ValueError, RuntimeError, TimeoutError) as error:
            self.events.put(("error", str(error)))

    def _process_events(self) -> None:
        try:
            while True:
                event, value = self.events.get_nowait()
                if event == "result":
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
        except queue.Empty:
            pass
        self.root.after(50, self._process_events)


def main() -> None:
    root = tk.Tk()
    IdeaGui(root)
    root.mainloop()


if __name__ == "__main__":
    main()
