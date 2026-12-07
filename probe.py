#!/usr/bin/env python3
"""Send a single raw command: probe.py on|off|rgb R G B|white A W|bri N|effect HEX|speed N"""

import sys

import lamp

COMMANDS = {
    "on":     lambda: lamp.power(True),
    "off":    lambda: lamp.power(False),
    "rgb":    lambda r, g, b: lamp.rgb(int(r), int(g), int(b)),
    "white":  lambda a, w: lamp.white(int(a), int(w)),
    "bri":    lambda n: lamp.brightness(int(n)),
    "effect": lambda code: lamp.effect(int(code, 16)),
    "speed":  lambda n: lamp.speed(int(n)),
}

name, *args = sys.argv[1:]
command = COMMANDS[name](*args)
ok = lamp.WiFiLink().send(command)
print("sent:" if ok else "FAILED:", lamp.encode(command).hex(" "))
