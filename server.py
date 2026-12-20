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

import dmx
import lamp

PORT = 8765
APP_NAME = "DnD-Ambient-Control"

# A PyInstaller build unpacks web/ into a temp dir, so scenes and settings go to the user's data dir there.

FROZEN = getattr(sys, "frozen", False)
WEB = Path(getattr(sys, "_MEIPASS", Path(__file__).parent)) / "web"


def data_dir() -> Path:
    if not FROZEN:
        return Path(__file__).parent
    if sys.platform == "win32":
        base = Path(os.environ["APPDATA"])
    elif sys.platform == "darwin":
        base = Path.home() / "Library/Application Support"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    folder = base / APP_NAME
    folder.mkdir(parents=True, exist_ok=True)
    return folder


SCENES_FILE = data_dir() / "scenes.json"
SETTINGS_FILE = data_dir() / "settings.json"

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

# Moments: short light cues over the running scene, as (r, g, b, seconds) steps

MOMENTS = {
    "fireball": [(255, 120, 0, .08), (255, 200, 60, .08), (255, 80, 0, .15), (200, 40, 0, .2), (120, 20, 0, .3), (60, 10, 0, .4)],
    "heal":     [(60, 50, 10, .15), (140, 120, 30, .15), (220, 190, 60, .2), (255, 220, 90, .5), (200, 170, 60, .3), (120, 100, 30, .3), (60, 50, 15, .3)],
    "trap":     [(255, 0, 0, .06), (0, 0, 0, .06)] * 5 + [(255, 60, 0, .3)],
    "teleport": [(150, 0, 255, .07), (0, 0, 0, .05), (200, 100, 255, .07), (0, 0, 0, .05), (150, 0, 255, .1), (255, 255, 255, .08), (40, 0, 80, .3)],
    "nat20":    [(255, 200, 40, .1), (255, 255, 255, .08), (255, 180, 0, .12), (255, 255, 200, .08), (255, 200, 40, .4), (255, 160, 0, .5)],
    "nat1":     [(80, 80, 120, .4), (50, 50, 90, .4), (30, 30, 60, .5), (10, 10, 30, .6)],

    # Spells, one per damage type
    "lightningbolt": [(220, 230, 255, .05), (0, 0, 0, .04), (255, 255, 255, .06), (40, 60, 160, .08), (200, 220, 255, .05), (20, 30, 90, .3), (5, 10, 40, .4)],
    "witchbolt":     [(170, 80, 255, .06), (60, 20, 160, .05), (220, 180, 255, .04), (90, 30, 200, .07)] * 5 + [(50, 10, 120, .3), (15, 0, 40, .4)],
    "poisonspray":   [(60, 255, 0, .1), (120, 255, 20, .15), (80, 200, 0, .3), (50, 160, 10, .4), (30, 100, 0, .5), (10, 40, 0, .5)],
    "acidsplash":    [(200, 255, 0, .08), (160, 220, 0, .12), (220, 255, 40, .06), (120, 180, 0, .3), (60, 90, 0, .4), (20, 30, 0, .4)],
    "coneofcold":    [(200, 240, 255, .08), (120, 200, 255, .15), (60, 160, 255, .3), (40, 120, 220, .4), (20, 70, 140, .5), (10, 30, 60, .5)],
    "tidalwave":     [(0, 20, 60, .3), (0, 50, 130, .3), (20, 110, 200, .2), (200, 255, 255, .08), (120, 230, 255, .12), (30, 140, 160, .3), (10, 80, 100, .4), (0, 30, 40, .5)],
    "thunderwave":   [(255, 255, 255, .06), (150, 170, 255, .1), (60, 70, 180, .2), (30, 30, 100, .3), (10, 10, 40, .4)],
    "magicmissile":  [(120, 80, 255, .08), (10, 0, 30, .1)] * 3 + [(60, 30, 160, .3), (15, 5, 40, .3)],
    "guidingbolt":   [(255, 250, 220, .08), (255, 255, 255, .1), (255, 220, 120, .3), (255, 200, 80, .4), (120, 90, 30, .4), (40, 30, 10, .4)],
    "chilltouch":    [(80, 140, 110, .15), (140, 200, 170, .2), (60, 110, 90, .3), (30, 60, 50, .4), (10, 20, 20, .5)],
    "chainlightning": [(230, 240, 255, .05), (0, 0, 0, .03), (255, 255, 255, .05), (60, 80, 200, .1), (10, 15, 60, .3)],
    "icestorm":      [(220, 240, 255, .04), (20, 40, 80, .09), (200, 230, 255, .03), (30, 60, 110, .13), (240, 250, 255, .04), (20, 40, 90, .07)] * 4
                     + [(30, 70, 130, .4), (10, 25, 50, .5)],
    "earthquake":    [(140, 70, 20, .08), (60, 25, 5, .06), (180, 90, 30, .07), (40, 15, 0, .09)] * 8 + [(80, 40, 10, .5), (25, 10, 0, .6)],
    "viciousmockery": [(255, 0, 180, .1), (60, 0, 50, .08), (255, 40, 200, .1), (40, 0, 40, .08), (200, 0, 255, .15), (80, 0, 90, .3), (20, 0, 25, .4)],
}
# How a moment travels between lamps, with seconds per step: a wave goes round the room from lamp to lamp,
# a chain jumps between them in random order, a scatter starts each lamp at a random moment within the time
MOMENT_TRAVEL = {
    "fireball": ("wave", .12), "teleport": ("wave", .07), "nat20": ("wave", .08),
    "lightningbolt": ("wave", .05), "coneofcold": ("wave", .1), "thunderwave": ("wave", .06),
    "magicmissile": ("wave", .1), "tidalwave": ("wave", .15),
    "chainlightning": ("chain", .14), "icestorm": ("scatter", .4), "earthquake": ("scatter", .15),
}
MOMENT_NAMES = {
    "fireball": "Feuerball", "heal": "Heilung", "trap": "Falle", "teleport": "Teleport", "nat20": "Nat 20", "nat1": "Nat 1",
    "lightningbolt": "Blitz", "witchbolt": "Hexenblitz", "poisonspray": "Giftspritzer", "acidsplash": "Säurespritzer",
    "coneofcold": "Kältekegel", "tidalwave": "Flutwelle", "thunderwave": "Donnerwoge", "magicmissile": "Magisches Geschoss",
    "guidingbolt": "Lenkendes Geschoss", "chilltouch": "Kalte Hand", "chainlightning": "Kettenblitz",
    "icestorm": "Eissturm", "earthquake": "Erdbeben", "viciousmockery": "Gehässiger Spott",
}
COUNTDOWN_FINALE = [(255, 255, 255, .08), (255, 60, 0, .15), (255, 0, 0, .1), (0, 0, 0, .06), (255, 0, 0, .1), (120, 0, 0, .4), (40, 0, 0, .5)]


def clamp(value, lo, hi):
    return max(lo, min(hi, int(value)))


def step_color(steps: list, t: float) -> tuple:
    """Colour of (r, g, b, seconds) steps at time t; dark before they start, the last one after."""
    if t < 0:
        return (0, 0, 0)
    end = 0.0
    for r, g, b, hold in steps:
        end += hold
        if t < end:
            return (r, g, b)
    return tuple(steps[-1][:3])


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


class Runner:
    """Runs one background animation at a time; starting another stops the current one."""

    def __init__(self):
        self.stop = threading.Event()
        self.thread: threading.Thread | None = None

    def start(self, target, *args) -> None:
        self.cancel()
        self.stop = threading.Event()
        self.thread = threading.Thread(target=target, args=(self.stop, *args), daemon=True)
        self.thread.start()

    def cancel(self) -> None:
        self.stop.set()
        if self.thread and self.thread is not threading.current_thread():
            self.thread.join()
        self.thread = None


class Controller:
    def __init__(self):
        self.lock = threading.Lock()
        self.state = {
            "on": True, "kind": "color", "rgb": [255, 255, 255], "white": [0, 100],
            "brightness": 100, "effect": 0x89, "speed": 50, "ambience": None,
        }
        self.animation = Runner()  # ambiences, moments, countdown
        self.fade = Runner()  # brightness ramps of scene transitions
        self.countdown: tuple[float, float] | None = None  # start and end on the monotonic clock
        self.scenes = self._load_scenes()
        settings = self._load_settings()
        self.link = settings.get("link", "wifi")
        self.lamps: list[int] = settings.get("lamps", [1])  # DMX start addresses, in order around the room
        self.lamp = self._make_link(self.link)

    # Link: Wi-Fi to the master, or a USB-DMX cable into it

    def _make_link(self, name: str):
        if name == "dmx":
            if dmx.serial is None:
                log("USB-DMX braucht pyserial: pip install pyserial")
            return dmx.DMXLink(on_status=lambda ok: log("USB-DMX-Adapter gefunden" if ok else "USB-DMX-Adapter nicht gefunden"))
        return lamp.WiFiLink(on_status=lambda ok: log("Lampe verbunden" if ok else "Lampe nicht erreichbar – ist der Rechner im LED-WLAN?"))

    def start_link(self) -> None:
        """DMX streams levels from the first frame on, so a new link gets the whole state at once."""
        if not self.lamp.connect():
            log("USB-DMX-Adapter nicht gefunden" if self.link == "dmx" else "Lampe nicht erreichbar – ist der Rechner im LED-WLAN?")
        if self.link == "dmx":
            self.lamp.send(lamp.layout(self.lamps))
            self._restore()

    def set_lamp_count(self, count: int) -> None:
        """Lamps at A001, A011, A021 … around the room. One lamp means the slaves mirror the master."""
        with self.lock:
            self.lamps = [1 + 10 * i for i in range(clamp(count, 1, 12))]
            log(f"Lampen: {len(self.lamps)}")
            self._save_settings()
            self.lamp.send(lamp.layout(self.lamps))
            self._restore()

    def _lamp_count(self) -> int:
        """Lamps the app lights one by one: over Wi-Fi only the master, which the slaves mirror."""
        return len(self.lamps) if self.link == "dmx" else 1

    def _paint(self, colors: list[tuple]) -> None:
        """One (r, g, b) per lamp in layout order; a single colour lights them all."""
        if all(c == colors[0] for c in colors):
            self.lamp.send(lamp.rgb(*colors[0]))
        else:
            self.lamp.send(lamp.colors(colors))

    def set_link(self, name: str) -> None:
        with self.lock:
            if name == self.link or name not in ("wifi", "dmx"):
                return
            log("Verbindung: " + ("USB-DMX" if name == "dmx" else "WLAN"))
            self.link = name
            self._save_settings()
            self.lamp.on_status = None
            self.lamp.disconnect()
            self.lamp = self._make_link(name)
            self.start_link()

    def _load_settings(self) -> dict:
        return json.loads(SETTINGS_FILE.read_text(encoding="utf-8")) if SETTINGS_FILE.exists() else {}

    def _save_settings(self) -> None:
        SETTINGS_FILE.write_text(json.dumps({"link": self.link, "lamps": self.lamps}, indent=2), encoding="utf-8")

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
                    self._apply_scene(scene["state"], bool(req.get("fade")))
                return
            if req.get("moment") in MOMENTS:
                log(f"Moment {MOMENT_NAMES[req['moment']]}")
                return self._play_moment(req["moment"])
            if "countdown" in req:
                return self._start_countdown(int(req["countdown"]))
            if status := describe(req):
                log(*status)
            self._apply(req)

    def _apply(self, req: dict) -> None:

        s = self.state
        commands = []

        if "on" in req:
            self.fade.cancel()
            s["on"] = bool(req["on"])
            if not s["on"]:
                self._stop_ambience()
            commands.append(lamp.power(s["on"]))

        if "rgb" in req:
            self._stop_ambience()
            s["kind"], s["rgb"] = "color", [clamp(v, 0, 255) for v in req["rgb"]]
            commands.append(lamp.rgb(*s["rgb"]))

        if "white" in req:
            self._stop_ambience()
            s["kind"], s["white"] = "white", [clamp(v, 0, 100) for v in req["white"]]
            commands.append(lamp.white(*s["white"]))

        if "effect" in req:
            self._stop_ambience()
            s["kind"], s["effect"] = "effect", clamp(req["effect"], 0x87, 0x9C)
            commands.append(lamp.effect(s["effect"]))
            if "speed" not in req:
                commands.append(lamp.speed(s["speed"]))

        if "speed" in req:
            s["speed"] = clamp(req["speed"], 0, 100)
            if s["kind"] == "effect":
                commands.append(lamp.speed(s["speed"]))

        if "brightness" in req:
            self.fade.cancel()
            s["brightness"] = clamp(req["brightness"], 0, 100)
            commands.append(lamp.brightness(s["brightness"]))

        if commands:
            self.lamp.send(*commands)

        if req.get("ambience") in AMBIENCES:
            s["kind"], s["ambience"] = "ambience", req["ambience"]
            self._start_ambience(req["ambience"])

    # Transitions

    def _apply_scene(self, target: dict, fade: bool) -> None:
        """With fade, dips to dark and back; after a blackout, the scene fades in slowly."""
        self.fade.cancel()
        if not fade or not self.lamp.connected:
            return self._apply({"on": True, **target})
        level = target.get("brightness", self.state["brightness"])
        reveal = not self.state["on"]
        if reveal:
            self.lamp.send(lamp.brightness(0))
        else:
            self._ramp(threading.Event(), self.state["brightness"], 0, 0.4)
        self._apply({"on": True, **{k: v for k, v in target.items() if k != "brightness"}})
        self.state["brightness"] = level
        self.fade.start(self._ramp, 0, level, 4.0 if reveal else 0.8)

    def _ramp(self, stop: threading.Event, start: int, end: int, seconds: float) -> None:
        steps = max(1, round(seconds / 0.05))
        for i in range(1, steps + 1):
            self.lamp.send(lamp.brightness(round(start + (end - start) * i / steps)))
            if stop.wait(seconds / steps):
                return

    # Moments and the countdown borrow the light, then hand it back to the scene

    def _play_moment(self, name: str) -> None:
        self.fade.cancel()
        self.animation.start(self._run_moment, MOMENTS[name], MOMENT_TRAVEL.get(name))

    def _run_moment(self, stop: threading.Event, steps: list, travel: tuple | None) -> None:
        self.lamp.send(lamp.power(True), lamp.brightness(100))
        if self._steps(stop, steps, travel):
            self._hand_back(stop)

    def _start_countdown(self, seconds: int) -> None:
        self.fade.cancel()
        if seconds <= 0:
            log("Countdown abgebrochen")
            self.countdown = None
            self.animation.cancel()
            return self._restore()
        log(f"Countdown {seconds // 60}:{seconds % 60:02d}")
        now = time.monotonic()
        self.countdown = (now, now + seconds)
        self.animation.start(self._run_countdown, *self.countdown)

    def _run_countdown(self, stop: threading.Event, start: float, end: float) -> None:
        """Glows from dim orange to bright red, pulsing faster towards zero, then bursts."""
        self.lamp.send(lamp.power(True), lamp.brightness(100))
        phase = 0.0
        while (left := end - time.monotonic()) > 0:
            p = 1 - left / (end - start)
            k = (0.35 + 0.65 * p) * (0.6 + 0.4 * math.cos(2 * math.pi * phase))
            self._paint([(int(255 * k), int(110 * (1 - p) * k), 0)])
            if stop.wait(0.1):
                return
            phase += 0.1 / (2 - 1.6 * p)
        if self._steps(stop, COUNTDOWN_FINALE):
            self._hand_back(stop)

    def _delays(self, travel: tuple | None) -> list:
        """Seconds each lamp starts late. A wave starts at a random lamp and goes round in a random direction."""
        n = self._lamp_count()
        if travel is None:
            return [0.0] * n
        kind, gap = travel
        if kind == "scatter":
            return [random.uniform(0, gap) for _ in range(n)]
        if kind == "chain":
            return [i * gap for i in random.sample(range(n), n)]
        first, direction = random.randrange(n), random.choice((1, -1))
        return [((i - first) * direction % n) * gap for i in range(n)]

    def _steps(self, stop: threading.Event, steps: list, travel: tuple | None = None) -> bool:
        """Plays (r, g, b, seconds) steps on every lamp, all at once or travelling as in MOMENT_TRAVEL;
        lamps not yet reached stay dark. False if stopped on the way."""
        delays = self._delays(travel)
        length = sum(hold for *_, hold in steps) + max(delays)
        start, shown = time.monotonic(), None
        while (t := time.monotonic() - start) < length:
            colors = [step_color(steps, t - d) for d in delays]
            if colors != shown:
                self._paint(colors)
                shown = colors
            if stop.wait(0.02):
                return False
        self._paint([step_color(steps, length) for _ in delays])
        return True

    def _hand_back(self, stop: threading.Event) -> None:
        """Restores from a fresh thread, so a request holding the lock can still join this one."""

        def restore():
            with self.lock:
                if not stop.is_set():
                    self._restore()

        threading.Thread(target=restore, daemon=True).start()

    def _restore(self) -> None:
        """Re-sends the current state and resumes a running countdown or ambience."""
        s = self.state
        if not s["on"]:
            return self.lamp.send(lamp.power(False))
        commands = [lamp.brightness(s["brightness"])]
        if s["kind"] == "color":
            commands.append(lamp.rgb(*s["rgb"]))
        elif s["kind"] == "white":
            commands.append(lamp.white(*s["white"]))
        elif s["kind"] == "effect":
            commands += [lamp.effect(s["effect"]), lamp.speed(s["speed"])]
        self.lamp.send(*commands)
        if self.countdown and self.countdown[1] > time.monotonic():
            self.animation.start(self._run_countdown, *self.countdown)
        elif s["kind"] == "ambience" and s["ambience"]:
            self._start_ambience(s["ambience"])

    # Ambiences: animations the lamp has no built-in program for

    def _stop_ambience(self) -> None:
        """A new light choice ends the ambience and the countdown."""
        self.animation.cancel()
        self.state["ambience"] = None
        self.countdown = None

    def _start_ambience(self, name: str) -> None:
        self._stop_ambience()
        self.state["ambience"] = name
        self.animation.start(getattr(self, f"_run_{name}"))

    def _pace(self) -> float:
        """Speed 0 halves the tempo, 100 doubles it."""
        return 2 ** ((50 - self.state["speed"]) / 50)

    def _flicker(self, stop: threading.Event, green: tuple, intensity: tuple, delay: tuple) -> None:
        """Each lamp flickers on its own."""
        while not stop.is_set():
            ks = [random.uniform(*intensity) for _ in range(self._lamp_count())]
            self._paint([(int(255 * k), int(random.randint(*green) * k), 0) for k in ks])
            stop.wait(random.uniform(*delay) * self._pace())

    def _run_fire(self, stop: threading.Event) -> None:
        self._flicker(stop, green=(60, 105), intensity=(0.7, 1.0), delay=(0.08, 0.22))

    def _run_candle(self, stop: threading.Event) -> None:
        self._flicker(stop, green=(85, 120), intensity=(0.75, 1.0), delay=(0.12, 0.35))

    def _run_lightning(self, stop: threading.Event) -> None:
        """Strikes at one lamp, lights its neighbours faintly, and may jump to a neighbour for the next flash."""
        night = (8, 12, 55)
        self._paint([night])
        while not stop.wait(random.uniform(3, 12) * self._pace()):
            n = self._lamp_count()
            strike = random.randrange(n)
            for _ in range(random.randint(1, 3)):
                distances = [min(abs(i - strike), n - abs(i - strike)) for i in range(n)]
                self._paint([(255, 255, 255) if d == 0 else (95, 97, 110) if d == 1 else night for d in distances])
                time.sleep(random.uniform(0.04, 0.1))
                self._paint([night])
                time.sleep(random.uniform(0.06, 0.2))
                strike = (strike + random.randint(-1, 1)) % n

    def _run_heartbeat(self, stop: threading.Event) -> None:
        """Lub-dub: a strong and a weaker red pulse, each fading in two steps, then a rest."""
        steps = [(red, 0, 0, hold) for peak in (255, 150) for red, hold in ((peak, .07), (peak * 2 // 5, .07), (40, .12))]
        while self._steps(stop, steps) and not stop.wait(0.6 * self._pace()):
            pass

    def _run_portal(self, stop: threading.Event) -> None:
        """Swirls between violet and cyan around the room, with a bright surge now and then."""
        phase = 0.0
        while not stop.is_set():
            if random.random() < 0.012:
                self._paint([(220, 200, 255)])
                stop.wait(0.08)
                continue
            n = self._lamp_count()
            ks = [(math.sin(phase + 2 * math.pi * i / n) + 1) / 2 for i in range(n)]
            self._paint([(int(150 * (1 - k)), int(200 * k), 255) for k in ks])
            stop.wait(0.1)
            phase += 0.1 / self._pace()

    def snapshot(self) -> dict:
        left = self.countdown[1] - time.monotonic() if self.countdown else 0
        return {
            "state": self.state, "connected": self.lamp.connected, "link": self.link, "lamps": self.lamps,
            "scenes": self.scenes, "countdown": round(left, 1) if left > 0 else None,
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
        elif self.path == "/api/link":
            ctl.set_link(str(self._body().get("link", "")))
        elif self.path == "/api/lamps":
            ctl.set_lamp_count(int(self._body().get("count", 1)))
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
    ctl.start_link()
    webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nBeendet.")
