#!/bin/sh
# Lokaler Web-Build
cd "$(dirname "$0")/.." && mkdir -p build/web
godot --headless --import 2>&1 | grep -iE "error" -A3
godot --headless --export-release Web build/web/index.html 2>&1 | grep -iE "error" -A3
true
