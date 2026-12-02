"""Live view of the controller's sensor stream, for checking wiring without the game.

Usage:
    pip install pyserial
    python scripts/sensor_monitor.py COM5
    python scripts/sensor_monitor.py COM5 --reset   # reboot the board first to catch MPR121 init errors

Shows the 16 touch values (left to right, 0-255) and the 6 raw IR ADC values (bottom to top, 0-4095),
plus any text the firmware prints (e.g. "MPR121 0x5C init failed (ESP_FAIL), SDA=21 SCL=22, ACK at: 0x5A").
A chip that fails is retried every second, so the message keeps showing up until the wiring is fixed.
Press Ctrl+C to quit.
"""

import argparse
import os
import struct
import sys
import time
from typing import Optional, Tuple

import serial

SYNC = 0xFF
ESCAPE = 0xFD
CMD_REPORT = 0x81
VERSION = 0x01
TOUCH_COUNT = 16
IR_COUNT = 6
PAYLOAD_SIZE = 4 + TOUCH_COUNT * 2 + IR_COUNT * 2

# Must match the firmware's I2C addresses / pin list, only used for labels.
IR_LABELS = ["GPIO13", "GPIO12", "GPIO14", "GPIO27", "GPIO26", "GPIO25"]


class FrameParser:
    """Same framing as chuniio / umiguri bridge: SYNC, escaped cmd/len/payload/checksum."""

    def __init__(self) -> None:
        self.started = False
        self.esc = False
        self.checksum = 0
        self.buf = bytearray()
        self.text = bytearray()

    def push(self, b: int) -> Tuple[Optional[bytes], Optional[str]]:
        if b == SYNC:
            self.started, self.esc, self.checksum = True, False, SYNC
            self.buf.clear()
            return None, None

        if not self.started:
            return None, self._push_text(b)

        if b == ESCAPE:
            self.esc = True
            return None, None
        if self.esc:
            self.esc = False
            b = (b + 1) & 0xFF

        self.buf.append(b)
        self.checksum = (self.checksum + b) & 0xFF
        if len(self.buf) < 2:
            return None, None

        expected = self.buf[1] + 3
        if len(self.buf) < expected:
            return None, None

        frame = bytes(self.buf)
        ok = self.checksum == 0 and frame[0] == CMD_REPORT
        self.started = False
        self.buf.clear()
        return (frame[2:-1] if ok else None), None

    def _push_text(self, b: int) -> Optional[str]:
        if b == 0x0A:
            line = self.text.decode("ascii", errors="replace").strip()
            self.text.clear()
            # The 115200-baud boot log decodes as short junk at 2M; real firmware messages are sentences.
            return line if len(line) >= 8 and " " in line else None
        if 0x20 <= b < 0x7F or b == 0x0D:
            self.text.append(b)
        if len(self.text) > 200:
            self.text.clear()
        return None


def bar(value: int, full: int, width: int = 20) -> str:
    n = max(0, min(width, value * width // full))
    return "#" * n + "." * (width - n)


TOUCH_SHOW_THRESHOLD = 8  # only for the "#" marker; real on/off thresholds live in chuniio


def render(touch, ir, ir_mask: int, rate: float, packets: int, messages) -> str:
    # Kept to ~16 lines so it redraws in place even in a short terminal pane.
    keys = "".join(f"{i + 1:4d}" for i in range(TOUCH_COUNT))
    vals = "".join(f"{v:4d}" for v in touch)
    marks = "".join(f"{'#' if v >= TOUCH_SHOW_THRESHOLD else '.':>4s}" for v in touch)
    lines = [
        f"packets: {packets}   rate: {rate:5.0f} Hz      (Ctrl+C to quit)",
        "TOUCH left->right   1-12 = mpr121-1 (0x5A), 13-16 = mpr121-2 (0x5C)",
        "key " + keys,
        "val " + vals,
        "    " + marks,
        "IR bottom->top (raw ADC 0-4095)",
    ]
    for i, v in enumerate(ir):
        valid = "" if ir_mask & (1 << i) else "  (ADC read failed)"
        lines.append(f"  {i + 1} {IR_LABELS[i]:7s} {bar(v, 4095, 30)} {v:5d}{valid}")
    lines.append("firmware messages:")
    lines += [f"  {m}" for m in messages[-3:]] or ["  (none)"]
    return "\n".join(line + "\x1b[K" for line in lines)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("port", help="serial port, e.g. COM5")
    ap.add_argument("--baud", type=int, default=2000000)
    ap.add_argument("--reset", action="store_true", help="pulse EN via RTS to reboot the board on open")
    args = ap.parse_args()

    os.system("")  # enable ANSI escapes on Windows consoles
    ser = serial.Serial(args.port, args.baud, timeout=0.05)
    if args.reset:
        ser.dtr = False
        ser.rts = True
        time.sleep(0.1)
        ser.rts = False
        time.sleep(0.05)
    ser.reset_input_buffer()

    parser = FrameParser()
    touch = [0] * TOUCH_COUNT
    ir = [0] * IR_COUNT
    ir_mask = 0
    packets = 0
    messages = []
    window_start, window_count, rate = time.monotonic(), 0, 0.0
    last_draw = 0.0

    sys.stdout.write("\x1b[2J")
    try:
        while True:
            for b in ser.read(4096):
                payload, text = parser.push(b)
                if text:
                    messages.append(text)
                if payload is None or len(payload) != PAYLOAD_SIZE or payload[0] != VERSION:
                    continue
                ir_mask = payload[2]
                touch = struct.unpack_from("<16H", payload, 4)
                ir = struct.unpack_from("<6H", payload, 4 + TOUCH_COUNT * 2)
                packets += 1
                window_count += 1

            now = time.monotonic()
            if now - window_start >= 1.0:
                rate = window_count / (now - window_start)
                window_start, window_count = now, 0
            if now - last_draw >= 0.1:
                last_draw = now
                sys.stdout.write("\x1b[H" + render(touch, ir, ir_mask, rate, packets, messages) + "\x1b[J")
                sys.stdout.flush()
    except KeyboardInterrupt:
        pass
    finally:
        ser.close()
    print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
