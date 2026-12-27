# The headset log and the build number

Two small pieces that make a headset test easy to follow up on. Both work
in any game without changes.

## The build number: which build is this?

Every build names itself the same way, for example **v0.1.4 build 5 6e75add**:

- **v0.1.4** is the version in `game.json`.
- **build 5** is the APK's version code, the number Android and Core Launcher compare. It goes up by one every
  time `bash tools/bump-version.sh` runs, so one build number names one release.
- **6e75add** is the Git commit it was built from. A **+** after it means the computer that built it had changes
  that weren't committed yet.

You can read it in three places:

| Where | Who sees it |
| --- | --- |
| On the gym floor, small, just behind the arrow that points to FRONT | Anyone in a headset, standing in the middle of the gym |
| On the facilitator panel on the laptop, under the laptop's address | The person running a laptop test |
| The first line of every headset's log (below) | Whoever reads the log after the test |

When you write down a note from a headset test, write the build number with it.

How it works: `scripts/foundation/build_info.gd` (`BuildInfo`). When the game runs from the project folder it
reads the numbers live from `game.json`, `export_presets.cfg` and Git. A built APK has none of those, so just
before every build `tools/stamp-build.sh` writes them into `config/build.json`, which goes inside the APK. The
build tools (`install-headsets.sh`, `install-headsets.ps1`, `build-core.sh`) run it for you, and
`bump-version.sh` refreshes it. The stamp isn't committed, so it only ever holds the build that was just made.

A game with its own world (not the starter gym) places the plate itself: `add_child(BuildInfo.plate())`, then
move it somewhere a tester can read it but students won't notice.

## The headset log: what happened on this headset?

Every headset keeps its own diary of each time the game runs (`scripts/foundation/session_log.gd`, the
`SessionLog` autoload). It is on in every build and costs almost nothing. One file per launch, the newest 12 kept,
in the game's own folder on the headset (`files/session/`).

A log looks like this:

```
15:02:11 [build] New Experience v0.1.4 build 5 6e75add (built 2026-11-24 14:50 UTC), Godot 4.7.2-stable, Android A9210, 2026-11-24 15:02:11 UTC
15:02:14 [main] role=player xr=true headless=false core=true, ready 2400 ms after launch
15:02:20 [scene] lobby
15:03:40 [scene] play
15:04:10 [fps] play: 89 fps, longest frame 31 ms
15:05:02 [hitch] 74 ms play, doing building the market
15:09:30 [session] headset off (or the app sent to the back)
15:09:52 [session] headset on
15:20:41 [session] closed, 1 hitches
```

What goes in it:

- the build, the headset model and the time, first;
- each scene the class moves to;
- every error and warning from the game's code;
- the frame rate every 30 seconds, and any frame that took longer than 50 ms (a "hitch", which a student feels as
  a stutter), outside fades;
- the headset being taken off and put back on;
- any printed line whose tag is in the `KEEP` list at the top of `session_log.gd` (`[net]`, `[align]`, `[room]`,
  `[core quality]` and so on). A game adds its own tag to that list to get its lines in.

**No student's name is ever written.** The game never prints one, and as a second guard the log replaces this
headset's own first name with `<name>` if it ever turns up in a line (CLAUDE.md: a name never goes in a log line).

Times in the log are UTC.

### Getting the logs off the headsets

After a test, plug the headsets into the Mac (or connect them over Wi-Fi adb) and run, from the game's folder:

```
bash tools/pull-logs.sh                      # every headset plugged in by USB
bash tools/pull-logs.sh --wifi 192.168.1.158    # also one on Wi-Fi adb (repeat --wifi for more)
```

It copies each headset's logs (and the engine's full log of the last launch) into
`headset-runs/<date>/<model>-<serial>/` and prints a few lines about each headset's latest run: its build, how
long it ran, the scenes, the errors, the hitches and the lowest frame rate. That folder isn't committed. Paste the
summary into the test's notes, or attach a log when you report a problem.

`bash tools/log-summary.sh <file>` prints the same summary for any one log.

This works on the debug builds the template's tools make (`install-headsets.sh` and `build-core.sh` both make
debug builds). If headsets are shared, check nobody is in a session before plugging one in.

### For code

- `SessionLog.doing("building the market")` before something slow on purpose, and `SessionLog.doing("")` after,
  so a hitch while it runs is named.
- `--no-session-log` (after `--`) turns the file off; `--session-log=<path>` writes to that file instead.
- The simulated students (`scenes/bot.tscn`) don't write logs.
- `tests/test_build_info.gd` checks both pieces (run by `tools/check.sh`).
