# Build the game for one headset type and install it on every headset plugged in (or connected over Wi-Fi adb),
# to run without Core Launcher (the laptop path). Windows PowerShell. The game's name and package come from game.json.
#
#   powershell -ExecutionPolicy Bypass -File tools\install-headsets.ps1 pico      # Pico 4 Ultra Enterprise
#   powershell -ExecutionPolicy Bypass -File tools\install-headsets.ps1 htc       # HTC Vive Focus 3 and Focus Vision
#
# Options: -Wifi 192.168.1.39,192.168.1.160 (headsets with Wi-Fi adb on), -Apk file.apk (skip the build),
# -Launch (start the game on each headset after installing).
# Needs Godot 4.7.2 + Android export set up once (docs/install-windows.md steps 2-4) and adb.
param(
	[Parameter(Mandatory = $true, Position = 0)][ValidateSet("pico", "htc", "focus")][string]$Target,
	[string[]]$Wifi = @(),
	[string]$Apk = "",
	[switch]$Launch
)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Game = Get-Content -Raw (Join-Path $Root "game.json") | ConvertFrom-Json
$Pkg = $Game.package
$Title = $Game.title
$ApkName = ($Title -replace "[^A-Za-z0-9]", "")
if (-not $ApkName) { $ApkName = "Game" }
if ($Target -eq "pico") { $Preset = "Pico 4 Ultra"; $Out = "build\$ApkName.apk" }
else { $Preset = "HTC Vive Focus"; $Out = "build\$ApkName-HTC.apk" }

function Find-Tool([string[]]$names) {
	foreach ($n in $names) {
		if (-not $n) { continue }
		$c = Get-Command $n -ErrorAction SilentlyContinue
		if ($c) { return $c.Source }
		if (Test-Path $n) { return $n }
	}
	return $null
}

$Adb = Find-Tool @("adb", "$env:ANDROID_HOME\platform-tools\adb.exe", "C:\GameDev\tools\android-sdk\platform-tools\adb.exe")
if (-not $Adb) { Write-Host "adb not found: winget install --id Google.PlatformTools -e"; exit 1 }

if (-not $Apk) {
	$Godot = Find-Tool @($env:GODOT, "godot", "C:\GameDev\tools\godot\Godot_v4.7.2-stable_win64_console.exe")
	if (-not $Godot) { Write-Host "Godot not found. Do docs/install-windows.md step 2 (sets GODOT)."; exit 1 }
	Push-Location $Root
	try {
		New-Item -ItemType Directory -Force build | Out-Null
		if (-not (Test-Path .godot)) {
			Write-Host "== First run: importing assets (a few minutes)"
			& $Godot --headless --path . --import 2>&1 | Out-Null
		}
		$Tpl = @()
		if (-not (Test-Path android\build\build.gradle)) { $Tpl = @("--install-android-build-template") }
		Remove-Item -Force -ErrorAction SilentlyContinue $Out
		# The build stamp (what tools/stamp-build.sh writes on a Mac): which build this is, for BuildInfo on the headset
		$Ver = (Get-Content game.json -Raw | ConvertFrom-Json).version
		$Code = (Select-String -Path export_presets.cfg -Pattern '^version/code=(\d+)$' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value } | Measure-Object -Maximum).Maximum
		$Commit = ""; $Dirty = "false"
		if (Get-Command git -ErrorAction SilentlyContinue) {
			$Commit = (git rev-parse --short=7 HEAD 2>$null)
			if ($Commit -and (git status --porcelain --untracked-files=no 2>$null)) { $Dirty = "true" }
		}
		$Built = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm") + " UTC"
		New-Item -ItemType Directory -Force config | Out-Null
		$Stamp = '{"version": "' + $Ver + '", "build": ' + [int]$Code + ', "commit": "' + $Commit + '", "dirty": ' + $Dirty + ', "built": "' + $Built + '"}'
		[IO.File]::WriteAllText((Join-Path $Root "config\build.json"), $Stamp + "`n")
		Write-Host "== Build stamp: $Stamp"
		Write-Host "== Building $Preset -> $Out"
		& $Godot --headless --path . @Tpl --export-debug $Preset $Out
		if (-not (Test-Path $Out)) { Write-Host "Build failed (no $Out). Open Project > Export > $Preset in the editor to read the error."; exit 1 }
		$Apk = Join-Path $Root $Out
	} finally { Pop-Location }
}

foreach ($ip in $Wifi) {
	if ($ip -notmatch ":") { $ip = "${ip}:5555" }
	& $Adb connect $ip
}

$Serials = @()
foreach ($line in (& $Adb devices | Select-Object -Skip 1)) {
	$parts = $line -split "\s+"
	if ($parts.Count -lt 2) { continue }
	switch ($parts[1]) {
		"device" { $Serials += $parts[0] }
		"unauthorized" { Write-Host "!! $($parts[0]): put the headset on and tap Allow on the USB debugging prompt, then run this again." }
		"offline" { Write-Host "!! $($parts[0]) is offline: unplug and replug it." }
	}
}
if ($Serials.Count -eq 0) { Write-Host "No headsets found. Plug them in (USB-C data cable) with developer mode on."; exit 1 }

$Failed = 0
foreach ($s in $Serials) {
	$model = (& $Adb -s $s shell getprop ro.product.model).Trim()
	Write-Host "== Installing on $s ($model)"
	& $Adb -s $s install -r -d $Apk   # -d: a Core Launcher build may have a higher version code
	if ($LASTEXITCODE -ne 0) {
		Write-Host "!! Install failed on $s. If it says INSTALL_FAILED_UPDATE_INCOMPATIBLE, run: adb -s $s uninstall $Pkg  and try again."
		$Failed = 1
	} elseif ($Launch) {
		& $Adb -s $s shell monkey -p $Pkg 1 | Out-Null
	}
}
if ($Preset -eq "HTC Vive Focus") { Write-Host "== Done. On the headset: $Title is in the Library." }
else { Write-Host "== Done. On the headset: Library > Unknown sources > $Title." }
exit $Failed
