# Pro Wolfboard

Trick-Snowboarden im Browser und als Android-App, gebaut mit Godot 4.4 (GDScript, Compatibility-Renderer). Eigenständiges Spiel im Geist der großen Trick-Snowboarder der PS2-Zeit: eigener Fahrer (Cyborg-Werwolf Kalle Wolf), eigene Strecken, eigene Grafik.

## Strecken
Fünf Strecken, inspiriert von echten Bergen (Streckencharakter nachempfunden, nicht vermessen):
Kitzbühel (Streif), Laax (Crap Sogn Gion), Jackson Hole (Corbet's Couloir), Niseko, Verbier (Bec des Rosses).

## Steuerung
| Taste | Aktion |
|---|---|
| Pfeile / WASD | Lenken, Tempo, Bremsen; in der Luft drehen (Q / E schneller) |
| Leertaste / K | halten = ducken, loslassen = springen |
| Y / J | Trick: Flip (hoch = Frontflip, runter = Backflip, seitlich = Rodeo) |
| X / L | Grab (mit Richtung andere Grabs) |
| C / I | Grinden (mit Richtung Boardslide, Nosepress, Tailpress) |
| R / Esc / M | Neustart / Pause / Ton |

**Handy (Querformat):** linker Daumen = Joystick, rechts Tastenkreuz mit SPRUNG, TRICK, GRAB, GRIND. Gamepad: gleiche Anordnung, Schultertasten drehen schneller. `?track=1` bis `?track=5` startet direkt eine Strecke.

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
