"""Protocol and connection for the Oloaxolx ZQ01248EU master lamp (TCP, ELK-BLEDOM frames)."""

import socket
import threading

HOST, PORT = "192.168.2.3", 5000


def frame(*payload: int) -> bytes:
    """7e ff <6 payload bytes, padded with ff> ef"""
    body = list(payload) + [0xFF] * (6 - len(payload))
    return bytes([0x7E, 0xFF, *body, 0xEF])


def power(on: bool) -> bytes:
    return frame(0x04, 0x01 if on else 0x00)


def rgb(r: int, g: int, b: int) -> bytes:
    return frame(0x05, 0x03, r, g, b, 0x01)


def white(amber: int, cold: int) -> bytes:
    """Amber and white LEDs, each 0–100."""
    return frame(0x05, 0x02, amber, cold)


def brightness(level: int) -> bytes:
    """0–100"""
    return frame(0x01, level)


def effect(code: int) -> bytes:
    """Built-in program 0x87–0x9c."""
    return frame(0x03, code, 0x03)


def speed(level: int) -> bytes:
    """0–100, slow to fast"""
    return frame(0x02, level)


class Lamp:
    """Persistent connection that reconnects once per send when the lamp drops it."""

    def __init__(self, host: str = HOST, port: int = PORT, on_status=None):
        self.addr = (host, port)
        self.sock: socket.socket | None = None
        self.lock = threading.Lock()
        self.on_status = on_status  # called with True/False when connectivity flips

    @property
    def connected(self) -> bool:
        return self.sock is not None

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

    def send(self, *frames: bytes) -> bool:
        data = b"".join(frames)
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
