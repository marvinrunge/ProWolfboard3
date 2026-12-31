#!/bin/bash
# Baut die signierte APK. Braucht JAVA_HOME, ANDROID_HOME (mit build-tools) und Godot-Android-Template.
# KEYSTORE: Pfad zum Schluessel, wird beim ersten Mal erzeugt.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"; KEYSTORE="${KEYSTORE:-$HOME/wolfboard.keystore}"; OUT="${1:-build/ProWolfboard.apk}"
PASS=wolfboard   # schuetzt nur die lokale Datei; der Schluessel selbst liegt nie im Repo
[ -f "$KEYSTORE" ] || "$JAVA_HOME/bin/keytool" -genkeypair -keyalg RSA -keysize 2048 -validity 10000 -alias wolf \
  -keystore "$KEYSTORE" -storepass $PASS -keypass $PASS -dname "CN=Pro Wolfboard"
mkdir -p ~/.config/godot "$(dirname "$OUT")"
cat > ~/.config/godot/editor_settings-4.4.tres <<T
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
T
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE" GODOT_ANDROID_KEYSTORE_RELEASE_USER=wolf GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=$PASS
[ -z "${VERSION_CODE:-}" ] || sed -i "s/^version\/code=.*/version\/code=$VERSION_CODE/" export_presets.cfg
"$GODOT" --headless --export-release Android "$OUT"
"$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)/apksigner" verify "$OUT" && ls -la "$OUT"
