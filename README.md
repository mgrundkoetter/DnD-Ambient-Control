# DnD-Ambient-Control

**English** · [Deutsch](README.de.md)

Control app for the battery-powered **Oloaxolx ZQ01248EU** par lights (6-in-1 RGBAW+UV), replacing the vendor's ["LED LAMP" app](https://apps.apple.com/app/id1449109039). Built for D&D nights, with mood scenes that pair light and sound and a thunderstorm whose thunder lands with each flash.

<p align="center">
  <img src="docs/screenshot-color.png" width="260" align="top" alt="Scenes and color wheel">
  <img src="docs/screenshot-effects.png" width="260" align="top" alt="Built-in lamp effects">
  <img src="docs/screenshot-ambience-de.png" width="260" align="top" alt="Ambiences, German UI">
</p>

## In action

Fireplace: the app animates the flicker and plays the crackling.

https://github.com/user-attachments/assets/f6536217-007e-4a39-84f9-2f883d547a33

Thunderstorm: thunder lands with each flash. Turn the sound on.

https://github.com/user-attachments/assets/2c73eba4-e9e0-4a38-b701-2d5a6a7be330

## Features

- Power, brightness, color (color wheel and swatches)
- White balance with separate amber and white LEDs, plus presets from candle-warm to cool white
- All of the lamp's built-in effects (jump, fade, pulse, strobe), with speed control
- App-animated ambiences: fireplace, candlelight, thunderstorm, heartbeat, portal
- Moments: fireball, healing, trap, teleport, nat 20, nat 1 flash light and sound over the running scene
- Soft scene transitions, blackout with a slow reveal, and a countdown that glows redder towards zero
- 20 ready-made scenes (tavern, market square, temple, underdark, ship at sea, boss fight …), plus your own saved scenes
- A synthesized soundscape per scene, with volume and mute
- Mac app: link a Spotify playlist to any scene instead of the synthesized sound
- Built-in help with a quick setup guide for the lamps (the ? at the top)
- Connection status with a reconnect button when the lamp drops out
- UI in English and German, following the system language; switch at the top right

## The lamps

<img src="docs/lamp.jpg" width="260" align="right" alt="Oloaxolx ZQ01248EU par light">

The **Oloaxolx ZQ01248EU** is a battery-powered par light with six 6-in-1 LEDs (red, green, blue, white, amber, UV), its own Wi-Fi, wireless DMX and an IR remote. The same lamp is sold under other brand names:

- Starlitflow
- ZonQoonz
- Light4Me Accu Par RGBWA-UV
- PURElight PIKO BAT MAX

<br clear="right">

## Setup

The app talks to **one** lamp, the master. The master relays everything to the other lamps over wireless DMX.

| Step | Where |
|---|---|
| Put one lamp into Wi-Fi mode (`WIFI` in the menu) | Master |
| Run the other lamps in sync/slave mode | Slaves |
| Join the master's `LED-xxx` Wi-Fi with the Mac | Mac |

If the Mac is also on Ethernet, internet keeps working.

## Mac app

Download `DnD-Ambient-Control.zip` from the [latest release](https://github.com/mgrundkoetter/DnD-Ambient-Control/releases/latest), unzip it and move the app to your Applications folder. The app is not notarized by Apple, so macOS blocks the first launch. Allow it under System Settings → Privacy & Security → "Open Anyway", or run:

```sh
xattr -dr com.apple.quarantine /Applications/DnD-Ambient-Control.app
```

To build it yourself, you need Xcode or the Xcode Command Line Tools.

```sh
./build-app.sh
open DnD-Ambient-Control.app
```

On first launch macOS asks for local network access. Allow it. You can then move the app to your Applications folder.

- Your own scenes are stored in `~/Library/Application Support/DnD-Ambient-Control/scenes.json`, Spotify links in `playlists.json` next to it.
- Spotify: tap "Edit", then the ♫ on a scene, and paste a playlist link. The app plays it in the Spotify desktop app over AppleScript. macOS asks once for permission to control Spotify. Downloaded playlists also play offline on the lamp Wi-Fi.
- After changing `web/` or `macos/`, run `./build-app.sh` again.

## Windows and Linux

Download from the [latest release](https://github.com/mgrundkoetter/DnD-Ambient-Control/releases/latest):

| System | File | Start |
|---|---|---|
| Windows | `DnD-Ambient-Control-windows.exe` | Double-click. SmartScreen warns because the file is unsigned: "More info" → "Run anyway". |
| Linux | `DnD-Ambient-Control-linux.tar.gz` | `tar -xzf DnD-Ambient-Control-linux.tar.gz && ./DnD-Ambient-Control` |

- It's the browser version packaged as a single file, so no Python install is needed.
- A console window shows the live status. Closing it quits the app.
- Your own scenes are stored in `%APPDATA%\DnD-Ambient-Control\scenes.json` (Windows) or `~/.local/share/DnD-Ambient-Control/scenes.json` (Linux).
- GitHub Actions builds both files on every push (`.github/workflows/build.yml`). A `v*` tag attaches them to its release.

## Browser version

This version needs no build. Use it, for example, to control the lamps from an iPhone:

```sh
caffeinate -i python3 server.py
```

- It opens `http://localhost:8765` automatically and prints a live status in the terminal.
- From an iPhone on the same lamp Wi-Fi, open `http://<Mac-IP>:8765`, e.g. `http://192.168.2.5:8765`.
- Your own scenes are stored in `scenes.json` in the project folder.
- In the browser, thunder, heartbeat and portal surges sound at random instead of in sync with the light.

## Protocol

The master listens on `192.168.2.3`, TCP port `5000`, and needs no handshake. Every command is 9 bytes in the ELK-BLEDOM format:

```
7e ff <6 payload bytes, padded with ff> ef
```

| Command | Payload | Values |
|---|---|---|
| On / off | `04 01` / `04 00` | |
| Color | `05 03 RR GG BB 01` | 0–255 |
| White | `05 02 AA WW` | amber, white, each 0–100 |
| Brightness | `01 XX` | 0–100 |
| Effect | `03 XX 03` | `0x87`–`0x9c` |
| Speed | `02 XX` | 0–100 |

A color command turns the amber and white LEDs off automatically. The protocol was worked out by capturing the vendor app's traffic with `rvictl` and `tcpdump`.

To send single commands for testing:

```sh
python3 probe.py rgb 255 0 0
python3 probe.py white 100 40
python3 probe.py effect 89
```

## Layout

| Path | Contents |
|---|---|
| `web/index.html` | UI, shared by the app and the browser version |
| `web/i18n.js` | UI strings in English and German |
| `web/sound.js` | Soundscapes (Web Audio, no audio files) |
| `web/help.js` | Help page in English and German |
| `macos/` | Swift app: window, lamp connection, scenes, ambiences |
| `build-app.sh` | Builds `DnD-Ambient-Control.app`, icon included |
| `.github/workflows/build.yml` | Builds the Windows and Linux versions |
| `windows/AppIcon.ico` | Windows icon |
| `server.py`, `lamp.py` | Python server for the browser version |
| `probe.py` | Sends single commands to the lamp |

The vendor manual ships with the lamp. It's left out of this repo for copyright reasons.

## Known limits

- The master's IP is hard-coded in `lamp.py` and `macos/Sources/LampConnection.swift`.
- The Wi-Fi protocol can't drive the UV LEDs.
- The slaves mirror the master, so all lamps always show the same light.
- Only effects `0x89` and `0x95` are verified on hardware. The rest follow the known ELK-BLEDOM mapping.
