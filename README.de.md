# DnD-Ambient-Control

[English](README.md) · **Deutsch**

Steuerung für die akkubetriebenen Par-Lights **Oloaxolx ZQ01248EU** (6 in 1 RGBAW+UV), als Ersatz für die Hersteller-App [„LED LAMP“](https://apps.apple.com/app/id1449109039). Gebaut für DnD-Abende: Stimmungsszenen mit Licht und passendem Sound, Gewitter mit Donner synchron zum Blitz.

<p align="center">
  <img src="docs/screenshot-color.png" width="260" align="top" alt="Szenen und Farbkreis">
  <img src="docs/screenshot-effects.png" width="260" align="top" alt="Eingebaute Lampeneffekte">
  <img src="docs/screenshot-ambience-de.png" width="260" align="top" alt="Atmo-Effekte, deutsche Oberfläche">
</p>

## In Aktion

Kaminfeuer: Die App animiert das Flackern und spielt das Knistern dazu.

https://github.com/user-attachments/assets/f6536217-007e-4a39-84f9-2f883d547a33

Gewitter: Der Donner kracht mit jedem Blitz. Ton einschalten!

https://github.com/user-attachments/assets/2c73eba4-e9e0-4a38-b701-2d5a6a7be330

## Funktionen

- An/Aus, Helligkeit, Farbe (Farbkreis und Farbtupfer)
- Weißton: Amber- und Weiß-LEDs getrennt regelbar, Presets von Kerzenwarm bis Kaltweiß
- Alle eingebauten Effekte der Lampe (Sprung, Verlauf, Pulsieren, Strobe) mit Tempo
- Atmo-Effekte, die die App selbst animiert: Kaminfeuer, Kerzenschein, Gewitter, Herzschlag, Portal
- Momente: Heilung, Falle, Teleport, Nat 20, Nat 1 blitzen mit Licht und Klang über die laufende Szene
- Zauber für jeden Schadenstyp, nach Element gruppiert: Blitz, Kettenblitz, Hexenblitz, Donnerwoge, Feuerball, Erdbeben, Kältekegel, Eissturm, Flutwelle, Giftspritzer, Säurespritzer, Magisches Geschoss, Gehässiger Spott, Lenkendes Geschoss, Kalte Hand
- Weiche Szenenwechsel, Blackout mit langsamer Enthüllung und ein Countdown, der bis null immer röter glüht
- 20 fertige Szenen (Taverne, Marktplatz, Tempel, Unterreich, Schiff auf See, Bosskampf …), eigene Szenen speicherbar
- Synthetisierte Soundkulisse pro Szene, Lautstärke und Stummschalter
- Mac-App: Spotify-Playlist pro Szene statt Synthi-Sound
- Eingebaute Hilfe (das ? oben), dazu die Lampen-Einstellungen für WLAN oder USB-DMX (das i neben dem Umschalter)
- Verbindungsstatus mit Button zum Neuverbinden, falls die Lampe wegfällt
- WLAN oder USB-DMX-Kabel zum Master, oben links umschaltbar
- USB-DMX: Jede Lampe hat ihre eigene Adresse. Blitze schlagen in einer Ecke ein, Feuerbälle fliegen durch den Raum, Effekte laufen von Lampe zu Lampe
- Oberfläche auf Deutsch und Englisch: folgt der Systemsprache, umschaltbar oben rechts

## Die Lampen

<img src="docs/lamp.jpg" width="260" align="right" alt="Oloaxolx ZQ01248EU Par-Light">

Die **Oloaxolx ZQ01248EU** ist ein akkubetriebenes Par-Light mit sechs 6-in-1-LEDs (Rot, Grün, Blau, Weiß, Amber, UV), eigenem WLAN, Funk-DMX und IR-Fernbedienung. Dieselbe Lampe gibt es auch unter anderen Markennamen:

- Starlitflow
- ZonQoonz
- Light4Me Accu Par RGBWA-UV
- PURElight PIKO BAT MAX

<br clear="right">

## Aufbau

Die App spricht nur mit **einer** Lampe, dem Master. Der verteilt alles per Funk-DMX an die übrigen Lampen.

| Schritt | Wo |
|---|---|
| Eine Lampe auf WLAN-Modus stellen (`WIFI` im Menü) | Master |
| Übrige Lampen im Sync-/Slave-Modus betreiben | Slaves |
| Mac mit dem WLAN `LED-xxx` des Masters verbinden | Mac |

Internet läuft parallel weiter, wenn der Mac per Kabel im Netz hängt.

Die App kann den Master statt per WLAN auch über ein USB-DMX-Kabel steuern.

| Schritt | Wo |
|---|---|
| FTDI-USB-DMX-Kabel („Open DMX“) an den DMX-Eingang stecken | Master |
| Adresse `A001` und Modus `10CH` (`Chnd` im Menü) einstellen | Master |
| Übrige Lampen im Sync-/Slave-Modus betreiben | Slaves |
| In der App oben links „USB-DMX“ wählen | Mac |

Steht `FAIL` auf `HOLd`, behalten die Lampen ihr Licht, wenn die App beendet wird.

Damit jede Lampe ihr eigenes Licht bekommt, stellst du neben dem Umschalter mit − und + die Zahl der Lampen ein. Die App zeigt dann die Adressen (`A001`, `A011`, `A021` …). Darauf stellst du die Lampen im Uhrzeigersinn rund um den Raum, jeweils mit `10CH` statt im Sync-Modus. Der Master gibt das ganze DMX-Signal per Funk weiter, ein eigener Sender ist nicht nötig.

## Mac-App

`DnD-Ambient-Control.zip` aus dem [aktuellen Release](https://github.com/mgrundkoetter/DnD-Ambient-Control/releases/latest) laden, entpacken und die App in den Programme-Ordner ziehen. Die App ist nicht von Apple notarisiert, deshalb blockiert macOS den ersten Start. Erlauben lässt er sich unter Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“, oder per:

```sh
xattr -dr com.apple.quarantine /Applications/DnD-Ambient-Control.app
```

Zum Selberbauen braucht es Xcode bzw. die Xcode Command Line Tools.

```sh
./build-app.sh
open DnD-Ambient-Control.app
```

Beim ersten Start fragt macOS nach Zugriff aufs lokale Netzwerk, diesen erlauben. Die App lässt sich danach in den Programme-Ordner ziehen.

- Eigene Szenen liegen unter `~/Library/Application Support/DnD-Ambient-Control/scenes.json`, Spotify-Links daneben in `playlists.json`.
- Spotify: Auf „Bearbeiten“ tippen, dann auf das ♫ einer Szene, und einen Playlist-Link einfügen. Die App spielt ihn per AppleScript in der Spotify-App ab. macOS fragt einmal, ob sie Spotify steuern darf. Heruntergeladene Playlists laufen auch offline im Lampen-WLAN.
- Nach Änderungen an `web/` oder `macos/` einfach `./build-app.sh` erneut ausführen.

## Windows und Linux

Download aus dem [aktuellen Release](https://github.com/mgrundkoetter/DnD-Ambient-Control/releases/latest):

| System | Datei | Start |
|---|---|---|
| Windows | `DnD-Ambient-Control-windows.exe` | Doppelklick. SmartScreen warnt, weil die Datei nicht signiert ist: „Weitere Informationen“ → „Trotzdem ausführen“. |
| Linux | `DnD-Ambient-Control-linux.tar.gz` | `tar -xzf DnD-Ambient-Control-linux.tar.gz && ./DnD-Ambient-Control` |

- Das ist die Browser-Variante als einzelne Datei, Python muss nicht installiert sein.
- Ein Konsolenfenster zeigt den Live-Status. Schließen beendet die App.
- Eigene Szenen liegen unter `%APPDATA%\DnD-Ambient-Control\scenes.json` (Windows) bzw. `~/.local/share/DnD-Ambient-Control/scenes.json` (Linux), die Wahl WLAN/USB-DMX in `settings.json` daneben.
- Linux: Für USB-DMX muss der Benutzer in der Gruppe `dialout` sein (`sudo usermod -aG dialout $USER`, danach neu anmelden).
- GitHub Actions baut beide Dateien bei jedem Push (`.github/workflows/build.yml`). Ein `v*`-Tag hängt sie an das zugehörige Release.

## Browser-Variante

Alternative ohne Build, z. B. zur Bedienung vom iPhone aus:

```sh
caffeinate -i python3 server.py
```

- Öffnet `http://localhost:8765` automatisch und zeigt im Terminal einen Live-Status.
- Vom iPhone im selben Lampen-WLAN: `http://<Mac-IP>:8765`, z. B. `http://192.168.2.5:8765`.
- Eigene Szenen liegen hier in `scenes.json` im Projektordner, die Wahl WLAN/USB-DMX in `settings.json`.
- USB-DMX braucht pyserial: `pip install pyserial`, in einem venv, falls Python globale Installationen ablehnt.
- Mit USB-DMX bleibt der Mac in seinem normalen Netz, und das iPhone erreicht ihn dort.
- Einschränkung: Donner, Herzschlag und Portal-Blitze klingen im Browser nicht synchron zum Licht, sondern zufällig.

## Protokoll

Der Master ist unter `192.168.2.3`, TCP-Port `5000` erreichbar. Ein Handshake ist nicht nötig. Jeder Befehl umfasst 9 Bytes, das ist das ELK-BLEDOM-Format:

```
7e ff <6 Nutzbytes, mit ff aufgefüllt> ef
```

| Befehl | Nutzbytes | Werte |
|---|---|---|
| An / Aus | `04 01` / `04 00` | |
| Farbe | `05 03 RR GG BB 01` | 0–255 |
| Weißton | `05 02 AA WW` | Amber, Weiß je 0–100 |
| Helligkeit | `01 XX` | 0–100 |
| Effekt | `03 XX 03` | `0x87`–`0x9c` |
| Tempo | `02 XX` | 0–100 |

Ein Farbbefehl schaltet Amber und Weiß automatisch ab. Ermittelt wurde das Protokoll per Mitschnitt der Original-App (`rvictl` + `tcpdump`).

Einzelbefehle zum Testen:

```sh
python3 probe.py rgb 255 0 0
python3 probe.py white 100 40
python3 probe.py effect 89
```

### DMX

Über USB-DMX sendet die App etwa 40-mal pro Sekunde einen Frame aus 513 Bytes mit 250 kBd, 8N2, jeweils nach einem Break. Jede Lampe belegt 10 Kanäle ab ihrer Startadresse (`A001`, `A011` …). Im Modus `10CH` liest sie:

| Kanal | Funktion |
|---|---|
| +0 | Dimmer |
| +1 – +6 | Rot, Grün, Blau, Weiß, Amber, UV |
| +7 | Strobe (0–10 aus) |
| +8 | Eingebautes Programm (0–9 aus) |
| +9 | Programmtempo |

Die App setzt die ersten sechs Kanäle jeder Lampe und zeichnet die Effekte selbst, die übrigen vier bleiben auf 0.

## Struktur

| Pfad | Inhalt |
|---|---|
| `web/index.html` | Oberfläche, gemeinsam für App und Browser |
| `web/i18n.js` | Texte der Oberfläche auf Englisch und Deutsch |
| `web/sound.js` | Soundkulissen (Web Audio, keine Audiodateien) |
| `web/help.js` | Hilfeseite und Lampen-Einrichtung je Verbindung, auf Deutsch und Englisch |
| `macos/` | Swift-App: Fenster, WLAN- und USB-DMX-Verbindung, Szenen, Atmo-Effekte |
| `build-app.sh` | Baut `DnD-Ambient-Control.app` inkl. Icon |
| `.github/workflows/build.yml` | Baut die Windows- und Linux-Version |
| `windows/AppIcon.ico` | Windows-Icon |
| `server.py`, `lamp.py` | Python-Server für Browser, Windows und Linux, samt WLAN-Verbindung |
| `dmx.py` | USB-DMX-Verbindung für den Python-Server |
| `probe.py` | Einzelbefehle an die Lampe schicken |

Das Herstellerhandbuch liegt der Lampe bei und ist aus urheberrechtlichen Gründen nicht im Repo.

## Bekannte Grenzen

- Die IP des Masters ist fest eingetragen, in `lamp.py` und `macos/Sources/LampConnection.swift`.
- UV ist über das WLAN-Protokoll nicht ansteuerbar. Über DMX ginge es, die App nutzt es aber noch nicht.
- Bei USB-DMX heißt „verbunden“, dass das Kabel gefunden wurde. Per DMX antwortet die Lampe nicht.
- Über WLAN spiegeln die Slaves den Master, alle Lampen leuchten also gleich. Licht pro Lampe gibt es nur über USB-DMX.
- Verifiziert sind nur die Effekte `0x89` und `0x95`, die übrigen folgen der bekannten ELK-BLEDOM-Belegung.
