@echo off
rem The spectator window (docs/spectator.md): each connected student's view in turn, 8 seconds each.
rem Double-click it on the facilitator laptop, or make a desktop shortcut to it (right-click, Send to, Desktop).
rem F11 switches full screen. Extra settings go after the name, for example:
rem   spectator-window.bat --fullscreen --screen=2      full screen on the TV or projector (screen 2)
rem   spectator-window.bat --cycle=12                   12 seconds on each student
rem   spectator-window.bat --server=192.168.1.20           a laptop that isn't this one (it is found by itself otherwise)
setlocal
set "ROOT=%~dp0.."
for %%F in ("%ROOT%\build\windows\*.exe") do (
	start "" "%%~fF" -- --role=spectator %*
	exit /b
)
if "%GODOT%"=="" set "GODOT=C:\GameDev\tools\godot\Godot_v4.7.2-stable_win64.exe"
start "" "%GODOT%" --path "%ROOT%" -- --role=spectator %*
