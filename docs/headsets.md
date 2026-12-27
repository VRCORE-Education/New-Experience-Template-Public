# Headsets: Pico 4 Ultra Enterprise, HTC Vive Focus 3 and Focus Vision

New Experience runs two ways (docs/ARCHITECTURE.md): under **Core Launcher** on Pico, which is how a class plays, and on
the **laptop path** (the facilitator laptop as server) for quick tests without a console.

## Under Core Launcher (Pico)

```
bash tools/build-core.sh            # build/core/NewExperience.apk and build/core/pack/ (content.pck, theme/)
```

The APK holds the code; the pack holds the art and sound, so Core Launcher can update art without reinstalling
the game. Bump `version/code` in the "Pico for Core Launcher" preset (`export_presets.cfg`) and `version` in
`game.json` together: a console only moves a headset on when the version changes. Opened by hand, that APK has no
art, so use the laptop path below to run without Core Launcher.

Shared headsets: bringing a game forward closes whatever VR app is open, and other people test on the same Picos.
Check nobody is mid-session before installing or launching.

## The laptop path (one command)

```
bash tools/install-headsets.sh pico  [--wifi 192.168.1.39] [--launch]
bash tools/install-headsets.sh htc   [--wifi IP] [--launch]     # Vive Focus 3 and Focus Vision
```

Windows: `powershell -ExecutionPolicy Bypass -File tools\install-headsets.ps1 pico -Wifi 192.168.1.39,192.168.1.160`.
Then run the laptop (`godot --path .`); the headsets find it on the Wi-Fi by themselves (UDP 7401, game port
7400). If discovery fails, put the laptop's address in `config/game.cfg` (`[network] server_ip`) and rebuild.
Godot's exports run `adb kill-server`, so run `adb connect <ip>:5555` again after a build for Wi-Fi headsets.

## One-time headset setup

**Pico 4 Ultra:** Settings > General > About, tap Software Version until Developer appears, turn on USB debugging,
plug in, accept the prompt. Enterprise units may hide this behind the Business Suite admin password.

**HTC Vive Focus 3 / Focus Vision:** Settings > Advanced > Developer, turn on USB debugging (on some firmware,
Settings > About > tap the build number seven times first, then Advanced shows Developer). Plug it in, put it on and
accept the USB debugging prompt. The game shows in the Library. Set up the play area as **Room scale**, not
Stationary or Seated, and set the floor height.

If an install fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE` (an older build signed with another key),
`adb uninstall com.example.newexperience` once and install again.

## Room boundary and comfort

- **Play space:** the game asks the headset for its room ("stage") space, so the world stays put across restarts.
  That needs a room-scale boundary. Without one, under 2 m a side, or with the floor set wrong, the headset shows a
  message saying what to fix (`RoomCheck`) and the laptop's log gets a `room_warning` event.
- **Square rooms (6 x 6 m, 9 x 9 m):** a square has no long side to go by, so each headset takes the wall it faces as the
  front. Without Core Launcher's shared map, everybody faces the same wall when the game starts or they recentre.
- **Lining up:** in the gym, draw every headset's boundary over the same floor, or use Core Launcher's shared map.
  No student can line up on their own (there is no button for it), so every headset shares one floor. If the
  laptop says a seat's floor may be turned, that student faces the front wall, holds the headset's home button to
  recentre, and the game is restarted.
- **Nothing head-glued:** no view-space effects (a matcap by view normal, screen-space UVs) that slide when the head
  turns: in a headset that reads as warping and makes people sick. Only the wrist and fades follow the head.
- **Render scale stays 1.0** with the Compatibility renderer; MSAA, foveation, detail and refresh rate do the
  tuning (`Core.graphics`). Hold 90 fps.

## Performance samples

Every headset run under the Core SDK records a line per second to `user://core_perf/<date>.jsonl` on the headset
(fps, frame times, late frames during head turns, draw calls, triangles...). They calibrate the laptop's predicted
headset frame rate (the Core Launcher developer documentation). On a laptop, Tab in desktop test mode shows the
prediction. The frame rate test (`bash tools/headset/fps-test.sh pico --wifi IP`) copies them off the headset and
says, scene by scene, whether the game held 90 fps: see [frame-rate.md](frame-rate.md).

## HTC Vive Focus 3 and Focus Vision

Both run HTC's own OpenXR runtime, which Godot reaches through the Khronos loader (the `HTC Vive Focus` and
`HTC for Core Launcher` presets: Khronos loader on, vendor HTC, which adds the `com.htc.intent.category.VRAPP`
launcher category; hand, eye, lip and tracker features off so the store and the headset never demand them). Both
headsets use the same controllers, the Vive Focus 3 controller (`/interaction_profiles/htc/vive_focus3_controller`
in `openxr_action_map.tres`). Its grip is bound to `squeeze/click`, so it reads 0 or 1: version 1 of that profile
has no `squeeze/value`, and a runtime that refuses one path drops the whole profile. The game only reads grip past
0.6 and for the hand pose, so nothing is lost. The thumb rest and stick report touch (the face buttons don't), so a
thumb resting there reads as down.
`tests/test_headsets.gd` checks the presets, loaders and bindings.

Performance: both are Snapdragon XR2 (first generation), close to a Quest 2, at 90 Hz. `Core.graphics`
(core_quality.gd in the Core SDK) doesn't know them by name yet and treats them as an unknown headset: it starts at
level 3 (2x MSAA, most foveation) and steps down or up by measured frame time, so it still holds 90 fps. A named
HTC profile using the Quest 2 ladder belongs in the Core SDK, so ask VRCORE for it. HTC has no
refresh rate extension, so the refresh fallback does nothing there.

Under Core Launcher: `HEADSET=htc bash tools/build-core.sh` builds `build/core-htc/` (the APK with the Khronos
loader; the art pack is the same as Pico's).
