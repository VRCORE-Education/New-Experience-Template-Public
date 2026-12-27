# Install and build on a Windows PC

The steps below set up a fresh PC (PowerShell, about 3 GB of downloads). They put everything in `C:\GameDev\tools`;
any folder works if you change it in each step.

## 1. Godot 4.7.2 editor and export templates

```powershell
$Tools = "C:\GameDev\tools"
New-Item -ItemType Directory -Force $Tools | Out-Null
$G = "https://github.com/godotengine/godot/releases/download/4.7.2-stable"
Invoke-WebRequest "$G/Godot_v4.7.2-stable_win64.exe.zip" -OutFile "$Tools\godot.zip"
Expand-Archive "$Tools\godot.zip" -DestinationPath "$Tools\godot" -Force
Invoke-WebRequest "$G/Godot_v4.7.2-stable_export_templates.tpz" -OutFile "$Tools\templates.zip"
Expand-Archive "$Tools\templates.zip" -DestinationPath "$Tools\tpl" -Force
$TplDir = "$env:APPDATA\Godot\export_templates\4.7.2.stable"
New-Item -ItemType Directory -Force $TplDir | Out-Null
Copy-Item "$Tools\tpl\templates\*" $TplDir -Recurse -Force
[Environment]::SetEnvironmentVariable("GODOT", "$Tools\godot\Godot_v4.7.2-stable_win64.exe", "User")
```

## 2. Java 17 and the Android SDK

```powershell
winget install --id EclipseAdoptium.Temurin.17.JDK -e --accept-source-agreements --accept-package-agreements
winget install --id Google.PlatformTools -e
```

Reopen PowerShell, then:

```powershell
$Sdk = "C:\GameDev\tools\android-sdk"
# If this link 404s, copy the current "Command line tools only - Windows" link from
# https://developer.android.com/studio#command-line-tools-only
Invoke-WebRequest "https://dl.google.com/android/repository/commandlinetools-win-13114758_latest.zip" -OutFile "C:\GameDev\tools\cmdline.zip"
Expand-Archive "C:\GameDev\tools\cmdline.zip" -DestinationPath "$Sdk\cmdline-tools" -Force
Rename-Item "$Sdk\cmdline-tools\cmdline-tools" "latest"
[Environment]::SetEnvironmentVariable("ANDROID_HOME", $Sdk, "User")
$Mgr = "$Sdk\cmdline-tools\latest\bin\sdkmanager.bat"
cmd /c "echo y| $Mgr --licenses"
& $Mgr "platform-tools" "build-tools;36.1.0" "platforms;android-36" "ndk;29.0.14206865" "cmdline-tools;latest"
```

## 3. Tell Godot where Java and the SDK are

Open the editor once (`& $env:GODOT`), then **Editor > Editor Settings > Export > Android**: Java SDK Path (the
folder winget made under `C:\Program Files\Eclipse Adoptium\`) and Android SDK Path (`C:\GameDev\tools\android-sdk`).
Godot makes a debug keystore by itself on first export. That one is fine for `install-headsets.ps1`, but a Core
Launcher build (`tools/build-core.sh`) is signed with the game's own key from `C:\GameDev\signing-keys`
(`tools/signing-key.sh`), so every version a headset gets is signed the same way.

## 4. Build and install

```powershell
cd C:\Games\new-experience
& $env:GODOT --headless --path . --import
powershell -ExecutionPolicy Bypass -File tools\install-headsets.ps1 pico
```

The first export installs Godot's Android build template into `android/` (not committed).
