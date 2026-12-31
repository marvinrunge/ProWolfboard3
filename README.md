# Pro Wolfboard

Trick-Snowboarden im Browser, gebaut mit Godot 4.4 (GDScript, Compatibility-Renderer). Eigenständiges Spiel im Geist der großen Trick-Snowboarder der PS2-Zeit: eigener Fahrer (Kalle Wolf), eigene Strecken, eigene Grafik.

## Strecken
Fünf Strecken, inspiriert von echten Bergen (Streckencharakter nachempfunden, nicht vermessen):
Kitzbühel (Streif), Laax (Crap Sogn Gion), Jackson Hole (Corbet's Couloir), Niseko, Verbier (Bec des Rosses).

## Steuerung
| Taste | Aktion |
|---|---|
| Pfeile / WASD | Lenken, Tempo, Bremsen; in der Luft drehen und Flips |
| Leertaste | halten = ducken, loslassen = springen |
| X / J | Grab (mit Richtung andere Grabs) |
| C / K | Grinden |
| R / Esc / M | Neustart / Pause / Ton |

**Handy (Querformat):** linker Daumen = Joystick, rechts SPRUNG und GRAB; Rails werden automatisch gegriffen. Gamepads werden ebenfalls unterstützt. `?track=1` bis `?track=5` startet direkt eine Strecke.

## Android-App
APK (arm64): https://marvinrunge.github.io/ProWolfboard3/ProWolfboard.apk, auch über den Knopf im Spielmenü. Beim Installieren „Unbekannte Quelle“ erlauben.

## Veröffentlichung
`.github/workflows/pages.yml` testet alle Strecken, exportiert das Spiel und stellt es auf GitHub Pages.
Einmalig nötig: **Settings → Pages → Source: GitHub Actions**.

## Entwicklung
```
godot --headless --import
godot --headless --fixed-fps 60 --script res://tests/run_tracks.gd   # Testfahrer auf allen Strecken
godot --headless --export-release Web build/web/index.html
```
