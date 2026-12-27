# Set up a Mac to build and install

What a Mac needs to run the game on the laptop, run the tests and put builds on headsets. About 3 GB of downloads, once.

## 1. Install the tools

Open Terminal and paste this, one block at a time. It needs [Homebrew](https://brew.sh) first.

```bash
brew install --cask godot temurin@17 android-commandlinetools android-platform-tools
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
yes | sdkmanager --licenses >/dev/null
sdkmanager "platform-tools" "build-tools;36.1.0" "platforms;android-36" "ndk;29.0.14206865"
```

Check the version: `/Applications/Godot.app/Contents/MacOS/Godot --version` must say 4.7.2. If Homebrew gave a
different one, download `Godot_v4.7.2-stable_macos.universal.zip` from
https://github.com/godotengine/godot/releases/tag/4.7.2-stable and put Godot.app in Applications instead.

## 2. Godot's export templates and Android settings

```bash
T="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"; mkdir -p "$T"
curl -L -o /tmp/tpl.zip https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
unzip -q -o /tmp/tpl.zip -d /tmp/tpl && cp -R /tmp/tpl/templates/* "$T"/
G=/Applications/Godot.app/Contents/MacOS/Godot; S="$HOME/Library/Application Support/Godot/editor_settings-4.7.tres"
$G --headless --quit   # makes the settings file and the debug signing key, no window
cat >> "$S" <<EOS
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$(/usr/libexec/java_home -v 17)"
EOS
```

## 3. Get the game and check it

```bash
git clone https://github.com/<your account>/<the game's repo>.git
cd <the game's repo>
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --import
bash tools/check.sh
```

`check.sh` prints one PASS or FAIL line per test and ALL PASS at the end.

## 4. Build and install

Plug a headset in with USB (or connect it over Wi-Fi) and:

```bash
bash tools/install-headsets.sh pico     # Pico 4 Ultra Enterprise
bash tools/install-headsets.sh htc      # HTC Vive Focus 3 and Focus Vision
bash tools/build-core.sh                # what Core Launcher ships
```

Each headset needs developer mode turned on once: [headsets.md](headsets.md).
