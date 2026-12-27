# Working in a cloud Claude Code session

A Claude Code session on claude.ai/code runs on a fresh Linux machine each time. One command gets it ready:

```bash
bash tools/cloud-setup.sh            # Godot 4.7.2 and a virtual screen (Xvfb), for running and testing
bash tools/cloud-setup.sh --android  # also the export templates and Android SDK, for building APKs
```

It skips anything already installed, so it is safe to run again.

## What a cloud session can and can't do

| Can | Can't |
| --- | --- |
| Run every test (`bash tools/check.sh`) | Reach a headset: there is none on that machine |
| Run the game headless with simulated students | Show you a window (it can save screenshots: `tools/shot_scene.gd`) |
| Build the APKs and the Core Launcher pack | Install on headsets or the console (that needs a computer on the gym or office Wi-Fi) |
| Use the art already in Git | Add pieces from a bought pack that isn't in Git (leave that for a machine that has it) |
| Push to `main` | Use paid services without the owner's go-ahead |

For anything that has to happen on a real headset, use a computer that has the headsets.

## Before a push

```bash
bash tools/check.sh
```

All PASS, then commit with one or two plain sentences on what changed and why.
