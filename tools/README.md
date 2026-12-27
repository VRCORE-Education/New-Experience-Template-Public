# Tools

Every command runs from the repo's top folder. None of them has a game's name written in it: they read the title,
id and package from `game.json`, so they work unchanged in every game made from this template.

| Command | What it does |
| --- | --- |
| `python3 tools/new_game.py "Ocean Explorers" [--icon icon.png]` | Turns the template into a new game: title, game id, Android package, file names, laptop ports, Wi-Fi shout, version 0.1.0 and icon, in every file. `--dry-run` shows what it would change. `--check` checks the names agree (run by `check.sh`). |
| `bash tools/check.sh` | Every test, one PASS or FAIL line each. Run before every push. |
| `godot --headless --path . -s tools/journey_check.gd [-- --verbose] [--place=N]` | Looks over every scene and hallway of a Journey game (or the small example) for the mistakes headset playtests find, and plays every activity to its finish. Run by `check.sh`. See [docs/journey.md](../docs/journey.md). |
| `xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/journey_shots.gd -- out_folder --core-no-desktop` | Pictures of every place in a Journey game, with triangle and draw call counts. |
| `bash tools/install-headsets.sh pico` / `htc` | Mac or Linux: builds the game and installs it on every headset plugged in by USB (`--wifi IP` for Wi-Fi adb, `--apk FILE` to skip the build, `--launch` to start it). `pico` is the Pico 4 Ultra Enterprise, `htc` the HTC Vive Focus 3 and Focus Vision. |
| `powershell -ExecutionPolicy Bypass -File tools\install-headsets.ps1 pico` / `htc` | The same on Windows (`-Wifi IP`, `-Apk FILE`, `-Launch`). |
| `bash tools/build-core.sh` | Builds what Core Launcher ships: the APK and the art pack, in `build/core/`. `HEADSET=htc` for the HTC build (`build/core-htc/`), `HEADSET=all` for both. Signs with the game's one key from `C:\GameDev\signing-keys` and stops if it's the wrong one (`tools/signing-key.sh`: a new game sets its key there once). |
| `bash tools/build-laptop.sh` | Builds the Windows and Mac programs Core Launcher opens as the game's spectator window, and prints the options for uploading them. Needs Godot's export templates. See [docs/spectator.md](../docs/spectator.md). |
| `python3 -I tools/room_map.py MAP.zip` | How big a real room is and where its corners are, from its Pico map. `--save` keeps it in `config/room_map.json`, and without a file it works out the `[gym]` numbers that put the game's floor plan on that room. See "Start from the real room" in [docs/best-practices.md](../docs/best-practices.md). |
| `bash tools/headset/fps-test.sh pico --wifi IP` / `htc` | The frame rate test: installs the game on a real headset, takes it through every scene in `game.json` and prints PASS or FAIL per scene against 90 fps (`--each=SECONDS`, `--tour=a:60,b:90`, `--no-install`, `--report`). See `docs/frame-rate.md`. |
| `godot --headless --path <empty project> -s <repo>/tools/headset/make_walk_pack.gd -- content.pck game.apk <repo> walk.pck [cost]` (full paths) | The test pack for a speed test nobody has to wear: the headset's view goes round the places in `tools/headset/places.json` by itself. With `cost` it finds out which part of the picture is dear. See `docs/frame-rate.md`. |
| `xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/scene_cost.gd -- --role=local --core-no-desktop [--draws]` | What is drawn from each of those places, and what every script takes in a frame. Run it before and after a change. |
| `godot --headless --fixed-fps 10 --path . -s res://tools/whole_game.gd -- --role=local --core-no-desktop --bots=12` | The whole game in a few seconds, every scene four times over: script errors, and anything that keeps growing. `--each=SECONDS`, `--rounds=N`. |
| `bash tools/headset/pull-perf.sh` | Copies the frame rate samples off every connected headset into `perf-samples/`; `python3 tools/headset/perf_summary.py perf-samples/*.jsonl` makes the table. |
| `bash tools/bump-version.sh [0.2.0]` | Moves the version forward everywhere it lives at once (a console only updates a headset when the version changes), and with it the build number every headset shows. |
| `bash tools/stamp-build.sh` | Writes the build number into `config/build.json` so a built APK can show it. The build tools run it for you. |
| `bash tools/pull-logs.sh [--wifi IP]` | After a headset test: copies each headset's log, and any pictures from the Play tab's Save pictures button, into `headset-runs/<date>/` and prints a short summary of each. See [docs/headset-log.md](../docs/headset-log.md). |
| `bash tools/log-summary.sh FILE` | The same short summary for one headset log. |
| `bash tools/cloud-setup.sh [--android]` | Sets up a fresh cloud machine: Godot 4.7.2, and with `--android` the Android SDK for APK builds. |
| `godot --headless --path . -s tools/synty_used.gd -- --add` | If you buy a Synty pack: adds to Git exactly the pieces the game uses (the pack itself stays out of Git). Keep that repository private. |
| `godot --headless --path . -s tools/fix_synty_paths.gd` | Fixes a freshly unzipped Synty pack's upper and lower case paths, which break on the headset. |
| `godot --path . -s tools/shot_scene.gd -- scene.tscn out.png` | A picture of any scene with the headset's renderer, with its triangle and draw call counts. |
| `python3 tools/teacher_pdfs/make_pdfs.py` | Makes the teacher pages in `docs/teacher/` into printable PDF handouts in `docs/teacher/pdf/` (needs `pip install markdown pypdf` and Node with Playwright; words in `docs/teacher/pdf.json`). |
| `python3 tools/voice_lines.py` | Finds every spoken line in the game and writes the approval page, `docs/voice-approval.md`. `--approve all --by Sam` marks lines approved once the owner says so; `--check` is run by `check.sh`. |
| `python3 tools/make_voices.py --dry-run` | Shows which approved lines would be recorded with ElevenLabs and about how many credits it takes. `--yes` really records (paid: only with the owner's go-ahead). Never sends a line that isn't approved. See [docs/voices-music-sound.md](../docs/voices-music-sound.md). |
| `python3 tools/make_voices.py --language fr` | The same for a second language: the words in `assets/voice/text_fr.json`, recorded into `assets/voice/fr/` (paid, `--yes` only with the owner's go-ahead). |
| `python3 tools/size_check.py` | Keeps the download small: warns about .wav files, heavy audio, pictures over 1024 px and models over 4 MB, lists the biggest files, fails on a zip. Run by `check.sh`. |
| `python3 tools/make_sfx.py` | Shows which sound effects in `assets/sfx/plan.json` would be made with ElevenLabs. `--yes` really makes them (paid: only with the owner's go-ahead); a sound already made from the same words is skipped. In the plan, `"cue": true` starts a sound at its first loud moment, `"keep": 1.2` keeps that many seconds, `"loud": true` is for a fright, and `"done": true` is never made again. Every sound loses what a headset's small speakers can't play. |
| `xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/texture_check.gd -- --role=local --out=build/texcheck` | Close-up pictures of every textured thing at a child's eye height: run before and after shrinking textures and compare. |
| `python3 tools/text_check.py` | Checks the experience follows its own text guidelines: `docs/text-guidelines.md` and `config/text_style.cfg` agree, and the words students see have no misspelled names, leave-out words, long dashes or emoji (warns on long sentences). Run by `check.sh`. |
| `xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/text_board_shots.gd -- out.png` | One picture of every kind of text (boards, signs, speech, subtitles, floor paint, tags, prompts) in the experience's text style. |
| `node tools/sync_report.js <session folder>` | Checks every headset in a class session ended up in the same state. |

`tools/game-info.sh` is shared by the shell tools and reads the names from `game.json`.
| `godot --headless --path . -s tools/make_stand_in_avatars.gd` | Makes the simple student avatars in `assets/avatar/` again after you change the shapes in it. |
| `python3 tools/make_placeholder_art.py` | Makes the plain buttons, sparkles and store pictures again (needs `pip install pillow`). |
