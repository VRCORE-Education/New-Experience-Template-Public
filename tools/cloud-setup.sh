#!/usr/bin/env bash
# One-time setup for a cloud Claude Code session (claude.ai/code) on this repo. Safe to run again: it skips what is
# already installed.
#   bash tools/cloud-setup.sh            Godot 4.7.2 + Xvfb
#   bash tools/cloud-setup.sh --android  also export templates and the Android SDK (APK builds)
set -euo pipefail
GV=4.7.2
REL="https://github.com/godotengine/godot/releases/download/${GV}-stable"
mkdir -p /opt/godot-dl
if ! command -v godot >/dev/null || ! godot --version 2>/dev/null | grep -q "^${GV}"; then
  echo "[setup] Godot ${GV}"
  curl -sSL -o /opt/godot-dl/godot.zip "$REL/Godot_v${GV}-stable_linux.x86_64.zip"
  (cd /opt/godot-dl && unzip -oq godot.zip)
  install -m 755 "/opt/godot-dl/Godot_v${GV}-stable_linux.x86_64" /usr/local/bin/godot
fi
godot --version
command -v xvfb-run >/dev/null || { apt-get update -qq && apt-get install -y -qq xvfb; }
for a in "$@"; do
  case "$a" in
    --android)
      T="$HOME/.local/share/godot/export_templates/${GV}.stable"
      if [ ! -f "$T/android_release.apk" ]; then
        curl -sSL -o /opt/godot-dl/tpl.tpz "$REL/Godot_v${GV}-stable_export_templates.tpz"
        mkdir -p "$T" && (cd /opt/godot-dl && unzip -oq tpl.tpz && cp -r templates/* "$T/")
      fi
      # The Android SDK where Godot looks by default on Linux (~/Android/Sdk), with the platform, build-tools and
      # NDK versions this Godot's build template asks for (its config.gradle).
      SDK="$HOME/Android/Sdk"
      if [ ! -x "$SDK/cmdline-tools/latest/bin/sdkmanager" ]; then
        echo "[setup] Android command-line tools"
        curl -sSL -o /opt/godot-dl/clt.zip https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
        mkdir -p "$SDK/cmdline-tools" && rm -rf "$SDK/cmdline-tools/latest" "$SDK/cmdline-tools/cmdline-tools"
        unzip -oq /opt/godot-dl/clt.zip -d "$SDK/cmdline-tools" && mv "$SDK/cmdline-tools/cmdline-tools" "$SDK/cmdline-tools/latest"
      fi
      CFG="$(unzip -p "$T/android_source.zip" config.gradle)"
      ver() { echo "$CFG" | grep -E "^\s*$1\s*:" | head -1 | sed -E "s/.*:\s*'?([0-9.]+)'?.*/\1/"; }
      PKGS=("platform-tools" "platforms;android-$(ver compileSdk)" "build-tools;$(ver buildTools)" "ndk;$(ver ndkVersion)")
      if [ ! -d "$SDK/build-tools/$(ver buildTools)" ] || [ ! -d "$SDK/ndk/$(ver ndkVersion)" ]; then
        echo "[setup] Android SDK packages: ${PKGS[*]} (about 3 GB, a few minutes)"
        yes | "$SDK/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null 2>&1 || true
        "$SDK/cmdline-tools/latest/bin/sdkmanager" "${PKGS[@]}" >/dev/null
      fi ;;
  esac
done
# First import (class_name cache, textures). Needed once per fresh checkout.
cd "$(git rev-parse --show-toplevel)"
[ -d .godot ] || timeout 900 godot --headless --import >/dev/null 2>&1 || true
echo "[setup] done. Tests: bash tools/check.sh"
