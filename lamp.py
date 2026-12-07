"""Commands for the Oloaxolx ZQ01248EU master lamp, and its Wi-Fi link (TCP, ELK-BLEDOM frames)."""

import socket
import threading

HOST, PORT = "192.168.2.3", 5000

# Commands: what the controller asks of the lamps, independent of how it gets there


def layout(addresses: list[int]) -> tuple:
    """DMX start addresses, in order around the room."""
    return ("layout", list(addresses))


def power(on: bool) -> tuple:
    return ("power", bool(on))


def rgb(r: int, g: int, b: int) -> tuple:
    return ("rgb", r, g, b)


def colors(per_lamp: list[tuple]) -> tuple:
    """One (r, g, b) per lamp, in layout order."""
    return ("colors", list(per_lamp))


def white(amber: int, cold: int) -> tuple:
    """Amber and white LEDs, each 0–100."""
    return ("white", amber, cold)


def brightness(level: int) -> tuple:
    """0–100"""
    return ("brightness", level)


def effect(code: int) -> tuple:
    """Built-in program 0x87–0x9c."""
    return ("effect", code)


def speed(level: int) -> tuple:
    """0–100, slow to fast"""
    return ("speed", level)


# Wi-Fi frames: 7e ff <6 payload bytes, padded with ff> ef


def frame(*payload: int) -> bytes:
    body = list(payload) + [0xFF] * (6 - len(payload))
    return bytes([0x7E, 0xFF, *body, 0xEF])


def encode(command: tuple) -> bytes:
    """Wi-Fi reaches only the master, which the slaves mirror: per-lamp colours collapse to the first."""
    name, *args = command
    match name:
        case "layout": return b""
        case "power": return frame(0x04, 0x01 if args[0] else 0x00)
        case "rgb": return frame(0x05, 0x03, *args, 0x01)
        case "colors": return frame(0x05, 0x03, *args[0][0], 0x01) if args[0] else b""
        case "white": return frame(0x05, 0x02, *args)
        case "brightness": return frame(0x01, *args)
        case "effect": return frame(0x03, args[0], 0x03)
        case "speed": return frame(0x02, *args)
    raise ValueError(name)


class WiFiLink:
    """Persistent TCP connection that reconnects once per send when the lamp drops it."""

    def __init__(self, host: str = HOST, port: int = PORT, on_status=None):
        self.addr = (host, port)
        self.sock: socket.socket | None = None
        self.lock = threading.Lock()
        self.on_status = on_status  # called with True/False when connectivity flips

    @property
    def connected(self) -> bool:
        return self.sock is not None

    def connect(self) -> bool:
        return self.send()

    def _connect(self) -> None:
        self.sock = socket.create_connection(self.addr, timeout=2)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)

    def _drop(self) -> None:
        if self.sock:
            self.sock.close()
        self.sock = None

    def reconnect(self) -> bool:
        """Drops any half-dead connection and dials again."""
        with self.lock:
            self._drop()
        return self.send()

    def disconnect(self) -> None:
        with self.lock:
            self._drop()

    def send(self, *commands: tuple) -> bool:
        data = b"".join(map(encode, commands))
        with self.lock:
            was = self.connected
            for _ in range(2):
                try:
                    if not self.sock:
                        self._connect()
                    self.sock.sendall(data)
                    break
                except OSError:
                    self._drop()
            if self.on_status and self.connected != was:
                self.on_status(self.connected)
            return self.connected
