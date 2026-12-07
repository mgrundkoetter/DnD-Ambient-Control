"""Wired DMX through an FTDI USB cable (Open DMX style) into the master lamp, set to A001 and 10CH.

The master relays the whole DMX signal over its wireless DMX, so each lamp at its own address can
show its own light; slaves in sync mode mirror the master instead. DMX carries levels, not commands,
so this link keeps the lamps' state and streams it about 40 times a second. The built-in programs
are rendered here, on the colour channels, and chase around the room when there are several lamps.
Needs pyserial.
"""

import math
import threading
import time

try:
    import serial
    from serial.tools import list_ports
except ImportError:
    serial = None

FTDI_VENDOR = 0x0403

# Colour channel levels 0–255: red, green, blue, white, amber

RED, GREEN, BLUE = (255, 0, 0, 0, 0), (0, 255, 0, 0, 0), (0, 0, 255, 0, 0)
YELLOW, CYAN, MAGENTA = (255, 255, 0, 0, 0), (0, 255, 255, 0, 0), (255, 0, 255, 0, 0)
WHITE = (255, 255, 255, 0, 0)
DARK = (0, 0, 0, 0, 0)

# The seven-colour cycle, also the order of the single-colour pulse and strobe programs

SEVEN = [RED, GREEN, BLUE, YELLOW, CYAN, MAGENTA, WHITE]


def find_port() -> str | None:
    """The first FTDI serial port, e.g. /dev/cu.usbserial-BH00S4J3, /dev/ttyUSB0 or COM3."""
    ports = sorted(p.device for p in list_ports.comports() if p.vid == FTDI_VENDOR)
    return ports[0] if ports else None


class DMXLink:
    def __init__(self, on_status=None):
        self.on_status = on_status  # called with True/False when connectivity flips
        self.lock = threading.Lock()
        self.port: "serial.Serial | None" = None
        self.running = threading.Event()
        self.thread: threading.Thread | None = None
        self.last_scan = 0.0

        # Lamp state, guarded by lock

        self.addresses = [1]
        self.on, self.level, self.speed = True, 100, 50
        self.color = DARK
        self.colors: list[tuple] | None = None  # per lamp, overriding color
        self.effect: int | None = None
        self.effect_start = 0.0

    @property
    def connected(self) -> bool:
        return self.port is not None

    def connect(self) -> bool:
        if not self.thread:
            self._open()
            self.running.set()
            self.thread = threading.Thread(target=self._loop, daemon=True)
            self.thread.start()
        return self.connected

    def reconnect(self) -> bool:
        """Closes the port and looks for the adapter again."""
        with self.lock:
            self._close()
            self._open()
        return self.connected

    def disconnect(self) -> None:
        self.running.clear()
        if self.thread:
            self.thread.join()
        self.thread = None
        with self.lock:
            self._close()

    def send(self, *commands: tuple) -> bool:
        with self.lock:
            for name, *args in commands:
                match name:
                    case "layout": self.addresses = args[0]
                    case "power": self.on = args[0]
                    case "brightness": self.level = args[0]
                    case "speed": self.speed = args[0]
                    case "rgb":
                        self.color, self.colors, self.effect = (*args, 0, 0), None, None
                    case "colors":
                        self.colors, self.effect = [(*c, 0, 0) for c in args[0]], None
                    case "white":
                        amber, cold = args
                        self.color, self.colors, self.effect = (0, 0, 0, cold * 255 // 100, amber * 255 // 100), None, None
                    case "effect":
                        self.effect, self.effect_start = args[0], time.monotonic()
        return self.connected

    # Output

    def _loop(self) -> None:
        while self.running.is_set():
            start = time.monotonic()
            with self.lock:
                if not self.port and start - self.last_scan > 1:
                    self._open()
                if self.port:
                    try:
                        self._write(self._frame())
                    except (OSError, serial.SerialException):
                        self._close()
            time.sleep(max(0.0, 0.025 - (time.monotonic() - start)))

    def _frame(self) -> bytes:
        """10CH per lamp: dimmer, red, green, blue, white, amber, UV, strobe, program, speed."""
        t = time.monotonic() - self.effect_start
        dimmer = self.level * 255 // 100 if self.on else 0
        frame = bytearray(513)
        for lamp, address in enumerate(self.addresses):
            if not 1 <= address <= 503:
                continue
            if self.effect is not None:
                color = render(self.effect, t, self.speed, lamp, len(self.addresses))
            elif self.colors and lamp < len(self.colors):
                color = self.colors[lamp]
            else:
                color = self.color
            for i, value in enumerate([dimmer, *color]):
                frame[address + i] = max(0, min(255, int(value)))
        return bytes(frame)

    def _write(self, frame: bytes) -> None:
        """A break of at least 88 µs and a short mark start every frame."""
        self.port.break_condition = True
        time.sleep(0.00015)
        self.port.break_condition = False
        time.sleep(0.00002)
        self.port.write(frame)
        self.port.flush()

    # Serial port

    def _open(self) -> None:
        """Opens the adapter at 250 kBd, 8 data bits, 2 stop bits, no parity."""
        self.last_scan = time.monotonic()
        if serial is None or not (path := find_port()):
            return
        try:
            self.port = serial.Serial(path, 250000, bytesize=8, parity="N", stopbits=2, write_timeout=1)
        except (OSError, serial.SerialException):
            return
        if self.on_status:
            self.on_status(True)

    def _close(self) -> None:
        if not self.port:
            return
        try:
            self.port.close()
        except (OSError, serial.SerialException):
            pass
        self.port = None
        if self.on_status:
            self.on_status(False)


# Built-in programs, redrawn on the colour channels


def period(slow: float, speed: int) -> float:
    """Seconds per step at the given speed: `slow` at 0, a tenth of it at 100."""
    return slow * 0.1 ** (speed / 100)


def scale(color: tuple, k: float) -> tuple:
    return tuple(int(v * k) for v in color)


def mix(a: tuple, b: tuple, f: float) -> tuple:
    return tuple(int(x * (1 - f) + y * f) for x, y in zip(a, b))


def jump(colors: list, t: float, step: float, share: float) -> tuple:
    t += share * len(colors) * step
    return colors[int(t / step) % len(colors)]


def fade(colors: list, t: float, step: float, share: float) -> tuple:
    t += share * len(colors) * step
    i, f = int(t / step), t / step % 1
    return mix(colors[i % len(colors)], colors[(i + 1) % len(colors)], f)


def pulse(color: tuple, t: float, cycle: float, share: float) -> tuple:
    return scale(color, (1 - math.cos(2 * math.pi * (t / cycle + share))) / 2)


def strobe(colors: list, t: float, cycle: float) -> tuple:
    i = int(t / cycle)
    return colors[i % len(colors)] if t / cycle % 1 < 0.3 else DARK


def render(code: int, t: float, speed: int, lamp: int = 0, count: int = 1) -> tuple:
    """Lamp `lamp` of `count` runs ahead by its share of a cycle, so jumps, fades and pulses
    chase around the room. Strobes stay in step."""
    share = lamp / max(1, count)
    if code == 0x87: return jump([RED, GREEN, BLUE], t, period(1.2, speed), share)
    if code == 0x88: return jump(SEVEN, t, period(1.2, speed), share)
    if code == 0x89: return fade([RED, GREEN, BLUE], t, period(3, speed), share)
    if code == 0x8A: return fade(SEVEN, t, period(3, speed), share)
    if code == 0x92: return fade([RED, GREEN], t, period(3, speed), share)
    if code == 0x93: return fade([RED, BLUE], t, period(3, speed), share)
    if code == 0x94: return fade([GREEN, BLUE], t, period(3, speed), share)
    if 0x8B <= code <= 0x91: return pulse(SEVEN[code - 0x8B], t, period(3, speed), share)
    if code == 0x95: return strobe(SEVEN, t, period(0.6, speed))
    if 0x96 <= code <= 0x9C: return strobe([SEVEN[code - 0x96]], t, period(0.6, speed))
    return WHITE
