#!/usr/bin/env python3
"""Web control for the lamps. Run: python3 server.py (opens http://localhost:8765)"""

import json
import math
import os
import random
import re
import sys
import threading
import time
import uuid
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import lamp

PORT = 8765
APP_NAME = "DnD-Ambient-Control"

# A PyInstaller build unpacks web/ into a temp dir, so scenes go to the user's data dir there.

FROZEN = getattr(sys, "frozen", False)
WEB = Path(getattr(sys, "_MEIPASS", Path(__file__).parent)) / "web"


def scenes_file() -> Path:
    if not FROZEN:
        return Path(__file__).parent / "scenes.json"
    if sys.platform == "win32":
        base = Path(os.environ["APPDATA"])
    elif sys.platform == "darwin":
        base = Path.home() / "Library/Application Support"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    folder = base / APP_NAME
    folder.mkdir(parents=True, exist_ok=True)
    return folder / "scenes.json"


SCENES_FILE = scenes_file()

# Labels for the terminal log. The UI carries its own translated catalog.

EFFECT_NAMES = {
    0x87: "Sprung RGB", 0x88: "Sprung 7 Farben",
    0x89: "Verlauf RGB", 0x8A: "Verlauf 7 Farben", 0x92: "Verlauf Rot ↔ Grün", 0x93: "Verlauf Rot ↔ Blau",
    0x94: "Verlauf Grün ↔ Blau",
    0x8B: "Pulsieren Rot", 0x8C: "Pulsieren Grün", 0x8D: "Pulsieren Blau", 0x8E: "Pulsieren Gelb",
    0x8F: "Pulsieren Cyan", 0x90: "Pulsieren Magenta", 0x91: "Pulsieren Weiß",
    0x95: "Strobe 7 Farben", 0x96: "Strobe Rot", 0x97: "Strobe Grün", 0x98: "Strobe Blau", 0x99: "Strobe Gelb",
    0x9A: "Strobe Cyan", 0x9B: "Strobe Magenta", 0x9C: "Strobe Weiß",
}

AMBIENCES = {
    "fire": "Kaminfeuer", "candle": "Kerzenschein", "lightning": "Gewitter",
    "heartbeat": "Herzschlag", "portal": "Portal",
}

BUILTIN_SCENES = [
    ("taverne",     "Taverne",         {"kind": "white", "white": [100, 35], "brightness": 70}),
    ("markt",       "Marktplatz",      {"kind": "white", "white": [30, 100], "brightness": 90}),
    ("kamin",       "Kaminfeuer",      {"kind": "ambience", "ambience": "fire", "brightness": 80, "speed": 50}),
    ("lager",       "Lagerfeuer",      {"kind": "ambience", "ambience": "fire", "brightness": 50, "speed": 40}),
    ("kerzen",      "Kerzenschein",    {"kind": "ambience", "ambience": "candle", "brightness": 45, "speed": 40}),
    ("morgen",      "Morgendämmerung", {"kind": "white", "white": [100, 10], "brightness": 30}),
    ("tag",         "Tageslicht",      {"kind": "white", "white": [20, 100], "brightness": 100}),
    ("wald",        "Wald",            {"kind": "color", "rgb": [40, 160, 20], "brightness": 55}),
    ("tempel",      "Tempel",          {"kind": "color", "rgb": [255, 190, 60], "brightness": 80}),
    ("dungeon",     "Dungeon",         {"kind": "color", "rgb": [20, 30, 110], "brightness": 25}),
    ("unterreich",  "Unterreich",      {"kind": "effect", "effect": 0x8F, "speed": 15, "brightness": 35}),
    ("unterwasser", "Unterwasser",     {"kind": "effect", "effect": 0x94, "speed": 20, "brightness": 60}),
    ("schiff",      "Schiff auf See",  {"kind": "color", "rgb": [30, 80, 140], "brightness": 50}),
    ("magie",       "Arkane Magie",    {"kind": "effect", "effect": 0x90, "speed": 35, "brightness": 70}),
    ("portal",      "Portal",          {"kind": "ambience", "ambience": "portal", "brightness": 80, "speed": 50}),
    ("gift",        "Gift & Untote",   {"kind": "color", "rgb": [90, 255, 0], "brightness": 40}),
    ("gewitter",    "Gewitter",        {"kind": "ambience", "ambience": "lightning", "brightness": 100, "speed": 50}),
    ("herzschlag",  "Herzschlag",      {"kind": "ambience", "ambience": "heartbeat", "brightness": 80, "speed": 50}),
    ("kampf",       "Kampf",           {"kind": "effect", "effect": 0x8B, "speed": 65, "brightness": 100}),
    ("boss",        "Bosskampf",       {"kind": "effect", "effect": 0x93, "speed": 80, "brightness": 100}),
]


def clamp(value, lo, hi):
    return max(lo, min(hi, int(value)))


class StatusLog:
    """One line per action; repeated slider updates rewrite their own line."""

    def __init__(self):
        self.lock = threading.Lock()
        self.open_key = None

    def __call__(self, text: str, key: str | None = None) -> None:
        line = f"{time.strftime('%H:%M:%S')}  {text}"
        with self.lock:
            if key and key == self.open_key:
                print("\r\033[K" + line, end="", flush=True)
            else:
                print(("\n" if self.open_key else "") + line, end="" if key else "\n", flush=True)
            self.open_key = key


log = StatusLog()


def describe(req: dict) -> tuple[str, str | None] | None:
    """Readable status line and collapse key for a single UI request."""
    if "on" in req:
        return ("An" if req["on"] else "Aus"), None
    if "rgb" in req:
        r, g, b = req["rgb"]
        return f"Farbe  \033[48;2;{r};{g};{b}m    \033[0m  {r} {g} {b}", "rgb"
    if "white" in req:
        return f"Weiß   Amber {req['white'][0]} · Weiß {req['white'][1]}", "white"
    if "effect" in req:
        return f"Effekt {EFFECT_NAMES.get(req['effect'], hex(req['effect']))}", None
    if "speed" in req:
        return f"Tempo  {req['speed']}", "speed"
    if "brightness" in req:
        return f"Helligkeit {req['brightness']}", "brightness"
    if "ambience" in req:
        return f"Atmo   {AMBIENCES.get(req['ambience'], req['ambience'])}", None
    return None


class Controller:
    def __init__(self):
        self.lamp = lamp.Lamp(on_status=lambda ok: log("Lampe verbunden" if ok else "Lampe nicht erreichbar – ist der Rechner im LED-WLAN?"))
        self.lock = threading.Lock()
        self.state = {
            "on": True, "kind": "color", "rgb": [255, 255, 255], "white": [0, 100],
            "brightness": 100, "effect": 0x89, "speed": 50, "ambience": None,
        }
        self.ambience_stop = threading.Event()
        self.ambience_thread: threading.Thread | None = None
        self.scenes = self._load_scenes()

    # Scenes

    def _load_scenes(self) -> list[dict]:
        own = json.loads(SCENES_FILE.read_text(encoding="utf-8")) if SCENES_FILE.exists() else []
        builtin = [{"id": i, "name": n, "builtin": True, "state": {**s, "sound": i}} for i, n, s in BUILTIN_SCENES]
        return builtin + own

    def _save_scenes(self) -> None:
        own = [s for s in self.scenes if not s.get("builtin")]
        SCENES_FILE.write_text(json.dumps(own, indent=2, ensure_ascii=False), encoding="utf-8")

    def add_scene(self, name: str, sound: str | None = None) -> None:
        s = self.state
        snapshot = {"kind": s["kind"], "brightness": s["brightness"], "speed": s["speed"], "sound": sound}
        key = {"color": "rgb", "white": "white", "effect": "effect", "ambience": "ambience"}[s["kind"]]
        snapshot[key] = s[key]
        self.scenes.append({"id": uuid.uuid4().hex[:8], "name": name.strip()[:40] or "Szene", "state": snapshot})
        self._save_scenes()
        log(f"Szene gespeichert: {self.scenes[-1]['name']}")

    def delete_scene(self, scene_id: str) -> None:
        self.scenes = [s for s in self.scenes if s["id"] != scene_id or s.get("builtin")]
        self._save_scenes()

    # Commands

    def apply(self, req: dict) -> None:
        with self.lock:
            if "scene" in req:
                scene = next((s for s in self.scenes if s["id"] == req["scene"]), None)
                if scene:
                    log(f"Szene  {scene['name']}")
                    self._apply({"on": True, **scene["state"]})
                return
            if status := describe(req):
                log(*status)
            self._apply(req)

    def _apply(self, req: dict) -> None:

        s = self.state
        frames = []

        if "on" in req:
            s["on"] = bool(req["on"])
            if not s["on"]:
                self._stop_ambience()
            frames.append(lamp.power(s["on"]))

        if "rgb" in req:
            self._stop_ambience()
            s["kind"], s["rgb"] = "color", [clamp(v, 0, 255) for v in req["rgb"]]
            frames.append(lamp.rgb(*s["rgb"]))

        if "white" in req:
            self._stop_ambience()
            s["kind"], s["white"] = "white", [clamp(v, 0, 100) for v in req["white"]]
            frames.append(lamp.white(*s["white"]))

        if "effect" in req:
            self._stop_ambience()
            s["kind"], s["effect"] = "effect", clamp(req["effect"], 0x87, 0x9C)
            frames.append(lamp.effect(s["effect"]))
            if "speed" not in req:
                frames.append(lamp.speed(s["speed"]))

        if "speed" in req:
            s["speed"] = clamp(req["speed"], 0, 100)
            if s["kind"] == "effect":
                frames.append(lamp.speed(s["speed"]))

        if "brightness" in req:
            s["brightness"] = clamp(req["brightness"], 0, 100)
            frames.append(lamp.brightness(s["brightness"]))

        if frames:
            self.lamp.send(*frames)

        if req.get("ambience") in AMBIENCES:
            s["kind"], s["ambience"] = "ambience", req["ambience"]
            self._start_ambience(req["ambience"])

    # Ambiences: animations the lamp has no built-in program for

    def _stop_ambience(self) -> None:
        self.ambience_stop.set()
        if self.ambience_thread and self.ambience_thread is not threading.current_thread():
            self.ambience_thread.join()
        self.ambience_thread = None
        self.state["ambience"] = None

    def _start_ambience(self, name: str) -> None:
        self._stop_ambience()
        self.state["ambience"] = name
        self.ambience_stop = threading.Event()
        loop = getattr(self, f"_run_{name}")
        self.ambience_thread = threading.Thread(target=loop, args=(self.ambience_stop,), daemon=True)
        self.ambience_thread.start()

    def _pace(self) -> float:
        """Speed 0 halves the tempo, 100 doubles it."""
        return 2 ** ((50 - self.state["speed"]) / 50)

    def _flicker(self, stop: threading.Event, green: tuple, intensity: tuple, delay: tuple) -> None:
        while not stop.is_set():
            k = random.uniform(*intensity)
            self.lamp.send(lamp.rgb(int(255 * k), int(random.randint(*green) * k), 0))
            stop.wait(random.uniform(*delay) * self._pace())

    def _run_fire(self, stop: threading.Event) -> None:
        self._flicker(stop, green=(60, 105), intensity=(0.7, 1.0), delay=(0.08, 0.22))

    def _run_candle(self, stop: threading.Event) -> None:
        self._flicker(stop, green=(85, 120), intensity=(0.75, 1.0), delay=(0.12, 0.35))

    def _run_lightning(self, stop: threading.Event) -> None:
        night = lamp.rgb(8, 12, 55)
        self.lamp.send(night)
        while not stop.wait(random.uniform(3, 12) * self._pace()):
            for _ in range(random.randint(1, 3)):
                self.lamp.send(lamp.rgb(255, 255, 255))
                time.sleep(random.uniform(0.04, 0.1))
                self.lamp.send(night)
                time.sleep(random.uniform(0.06, 0.2))

    def _run_heartbeat(self, stop: threading.Event) -> None:
        """Lub-dub: a strong and a weaker red pulse, each fading in two steps, then a rest."""
        steps = [(red, hold) for peak in (255, 150) for red, hold in ((peak, 0.07), (peak * 2 // 5, 0.07), (40, 0.12))]
        while True:
            for red, hold in steps:
                self.lamp.send(lamp.rgb(red, 0, 0))
                if stop.wait(hold):
                    return
            if stop.wait(0.6 * self._pace()):
                return

    def _run_portal(self, stop: threading.Event) -> None:
        """Swirls between violet and cyan, with a bright surge now and then."""
        phase = 0.0
        while not stop.is_set():
            if random.random() < 0.012:
                self.lamp.send(lamp.rgb(220, 200, 255))
                stop.wait(0.08)
                continue
            k = (math.sin(phase) + 1) / 2
            self.lamp.send(lamp.rgb(int(150 * (1 - k)), int(200 * k), 255))
            stop.wait(0.1)
            phase += 0.1 / self._pace()

    def snapshot(self) -> dict:
        return {
            "state": self.state, "connected": self.lamp.connected,
            "scenes": self.scenes,
        }


ctl = Controller()

STATIC = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/i18n.js": ("i18n.js", "text/javascript; charset=utf-8"),
    "/sound.js": ("sound.js", "text/javascript; charset=utf-8"),
    "/help.js": ("help.js", "text/javascript; charset=utf-8"),
}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, status: int, body: bytes, ctype: str) -> None:
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _json(self, data=None) -> None:
        self._send(200, json.dumps(data if data is not None else ctl.snapshot()).encode(), "application/json")

    def _body(self) -> dict:
        length = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(length) or b"{}")

    def do_GET(self):
        if self.path in STATIC:
            name, ctype = STATIC[self.path]
            self._send(200, (WEB / name).read_bytes(), ctype)
        elif self.path == "/api/state":
            self._json()
        else:
            self._send(404, b"not found", "text/plain")

    def do_POST(self):
        if self.path == "/api/set":
            ctl.apply(self._body())
        elif self.path == "/api/reconnect":
            ctl.lamp.reconnect()
        elif self.path == "/api/scenes":
            body = self._body()
            ctl.add_scene(str(body.get("name", "")), body.get("sound"))
        else:
            return self._send(404, b"not found", "text/plain")
        self._json()

    def do_DELETE(self):
        m = re.fullmatch(r"/api/scenes/(\w+)", self.path)
        if not m:
            return self._send(404, b"not found", "text/plain")
        ctl.delete_scene(m.group(1))
        self._json()


if __name__ == "__main__":
    url = f"http://localhost:{PORT}"
    try:
        server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    except OSError:

        # Already running, e.g. a second double-click: show that instance instead.

        webbrowser.open(url)
        raise SystemExit(f"Port {PORT} ist belegt – läuft der Server schon in einem anderen Fenster?")

    # Lets the Windows console render the ANSI color swatches in the log.

    if sys.platform == "win32":
        os.system("")

    print(f"{APP_NAME}: {url}   (beenden mit Ctrl+C)\n")
    if not ctl.lamp.send():
        log("Lampe nicht erreichbar – ist der Rechner im LED-WLAN?")
    webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nBeendet.")
