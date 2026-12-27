# Frame rate: the headset test and the graphics warm-up

Every game holds 90 fps on the real headset, scene by scene (CLAUDE.md). Two pieces help with that: a test
that measures it on a real headset, and a warm-up that stops the freeze a headset gets the first time it draws
something new.

## The frame rate test

One command, from the repo's top folder on a Mac or Linux laptop, with the headset on the same Wi-Fi:

    bash tools/headset/fps-test.sh pico --wifi 192.168.1.158       # Pico 4 Ultra Enterprise
    bash tools/headset/fps-test.sh htc --wifi 192.168.1.160        # HTC Vive Focus 3 or Focus Vision

It builds and installs the game (`tools/install-headsets.sh`), makes this laptop the class's laptop, starts the game
on the headset, takes the class through every scene in `game.json` (90 seconds each; `--each=120` for longer, or
`--tour=lobby:60,play:300` to pick), copies the frame rate samples and the game's log off the headset, and prints
a line per scene:

    Pico 4 Ultra (a1b2c3): 290 seconds, refresh 90 Hz
      scene             secs   fps  slow  late%  turn    tris draws script  verdict
      whole run          290  89.7  86.1    0.4     0    112k    96    3.1  PASS
      lobby               85  89.9  88.0    0.1     0     64k    70    2.4  PASS
      play                85  89.5  84.2    0.6     0    150k   120    3.8  PASS
      wrap                85  89.8  87.5    0.2     0     90k    80    2.6  PASS

What the columns mean:

- **fps**: the median frame rate in that scene. **slow**: what it fell to in its slowest 5 seconds out of 100.
- **late%**: frames the headset had to show twice because the next one wasn't ready.
- **turn**: late frames while the head was turning. These are the ones that make people feel sick, so the target is 0.
- **tris** and **draws**: what the headset drew (triangles and draw calls). **script**: the game's own work per frame, in ms.

A scene **passes** when its median is 85 fps or more (within 5 of the 90 Hz refresh) and no frame was late while the
head turned. The first 5 seconds of each scene are left out (the change of scene itself). The command's exit code
is 0 when everything passed.

Everything from a run goes in `headset-runs/<date-time>/` (not in Git): the result, the game's log, the laptop's
log, errors and the warm-up's line. `--report` also adds the result to `docs/headset-runs.md`, newest first, and
pushes it. `--no-install` uses the build already on the headset; `--wifi` can be given several times for several
headsets at once.

Before a run:

- If headsets are shared, check nobody is in a session (starting the game closes
  whatever VR app is open).
- The headset has to stay awake: wear it, or cover the sensor between the lenses so it doesn't sleep on the table.
- Wi-Fi adb: plug the headset in by USB once and run `adb tcpip 5555`, then `--wifi IP` works until it restarts.

The pieces, for anyone changing them: `tools/headset/tour.gd` (the laptop side that steps through the scenes and
prints `[tour]` lines), `scripts/foundation/perf_marks.gd` (`PerfMarks`, on the headset: writes a line to
`user://core_perf/<date>-scenes.jsonl` at each change of scene, beside the Core SDK's one sample a second),
`tools/headset/pull-perf.sh` (copies both files off every connected headset into `perf-samples/`) and
`tools/headset/perf_summary.py` (the table and the verdict). `tests/test_warmup.gd` checks the marks and the summary.

## Finding what costs too much (the speed test)

When a scene is slow, `SpeedTest` (`scripts/foundation/speed_test.gd`) finds out why on the real headset. It asks the
student to stand still and look one way, then draws the scene as it is, with one part changed, as it is again, and so
on. Set `[performance] speed_test=true` in `config/game.cfg` for one test build, and list what to look at in
`Game.install_player`:

    SpeedTest.views = [["trees", "the trees", -40.0, 5.0, ["", "hide:Trees", "", "shade_off", "small_picture", "all_off", ""]]]

The parts are explained at the top of the file. Results go to the headset's log (`[perf] speed`) and to
`user://core_perf/<date>-speed.jsonl`, which `tools/headset/pull-perf.sh` copies. **Never ship a build with it on**;
`tests/test_journey.gd` fails while it is true.

What an outdoor game learned with it on a Pico 4 Ultra:

- The cost was leaves painted over each other 9 to 13 times. Fewer, solid cut-out leaves took about 60 percent of the
  crowns' triangles away. Shadows, small pieces and far trees cost almost nothing.
- A distant forest of single cards that turn to face the student is one draw call (`JourneyWorld.far_cards`). It
  replaced 18 real trees and halved the scene's triangles.
- A floor worked out dot by dot in a shader cost about 1 ms more than two small pictures that look the same.
- The headset spends about 6.3 of its 11.1 ms with nothing drawn, so a scene has under 5 ms.
- From inside the app, the graphics chip's time always reads 0 on a Pico. Read `PxrMetric` lines from `adb logcat`.
- About 10 fps for a stretch means the headset was outside its boundary. Ignore those seconds.
- "Foveation with subsampled images ... disabled" in the log is a false alarm.
- Never search the whole scene (`find_children`) every frame, and hide characters nobody can see.

What an indoor game learned the same way on a Pico 4 Ultra:

- Lighting walls and furniture dot by dot was 8 to 12 of the 14 ms the graphics chip took. It is the first thing to look at in a game
  with its own light shader.
- Words, glass, dust and the room's edge were under 1 ms each, and turning the smoothing of edges (MSAA) off saved nothing.
- `atan` for every dot is dear. Working out a lamp's reach along a square instead of round a circle saved 2.2 to 3.3 ms and looked the same.
- What a still lamp reaches never changes with where anybody looks from. Draw it once on a map of the floor, again when a door moves, and
  let the walls read that map. (Written and built in, but not measured on a headset yet.)
- Drawing the solid things first in one plain colour, so that what they hide isn't lit, made it slower. The Pico's chip already does that by itself.
- The biggest cost in the scripts was one new piece that did its work every frame. Time the scripts after every new piece (`tools/scene_cost.gd`).

## Many still pieces: join them

A headset pays for every separate thing it draws, so a room of 200 small pieces is slow even with few triangles. `JoinStill`
(`scripts/world/join_still.gd`) joins the still ones into a few meshes once the scenery is built, and nothing changes to look at:

    JoinStill.join(room, [door, drawer], [lamp_glass])     # at the end of Game.install_world, before ShaderWarmup

First comes everything still. The second list is what moves or hides as one thing (each becomes its own few meshes). The third is pieces that
somebody changes later, which stay as they are. **Anything that moves, turns, hides or changes colour later and isn't named is stuck
to the wall for good**, so walk through the game after adding it. Things to pick up, words, people and see-through things are left alone by
themselves. In one game this and a little tidying took one view from 296 draws to 124. The template's starter example is too
small to need it.

## Before a headset is there: what each place costs, and the whole game in one go

`tools/headset/places.json` lists the places to look from in each scene. Put the busiest ones there: where most is in view, and close up to
whatever is made of the most dots. Two tools and the test below use the same list.

    xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/scene_cost.gd -- --role=local --core-no-desktop

prints what is drawn from each place, and what every script takes in a frame. A computer's times say nothing about a headset's, so run it before and
after a change and compare the two.

    godot --headless --fixed-fps 10 --path . -s res://tools/whole_game.gd -- --role=local --core-no-desktop --bots=12

runs every scene four times over with simulated students, in a few seconds. It fails on a script error and on anything that keeps growing
from round to round.

## The speed test nobody has to wear

The tests above need somebody to walk about in the headset. In this one the headset lies on a table and its picture goes round the places by itself,
looking left and right at each. **Nobody may wear it meanwhile**, because the picture moves without them.

1. Ask first, as for every test on a shared headset. Put it on its charger, inside its boundary, with the sensor between the lenses covered.
2. Make a debug build, and then the test copy of its content pack. `walk` is any folder with an empty `project.godot` in it:

       godot --headless --path walk -s "$PWD/tools/headset/make_walk_pack.gd" -- "$PWD/build/core/pack/content.pck" "$PWD/build/core/<Game>.apk" "$PWD" "$PWD/walk.pck"

3. Install the build, and put the pack in the game's own files, which only a debug build allows (its package is in `game.json`):

       adb push walk.pck /data/local/tmp/ && adb shell run-as <package> cp /data/local/tmp/walk.pck files/test_content.pck

4. Run `fps-test.sh` with `--no-install`, giving each scene 12 seconds for every place in it. The table then has a line for each place.
5. Take the pack off again: `adb shell run-as <package> rm files/test_content.pck`.

To find out **what** costs so much there, add `cost` at the end of step 2. The view then stands still at each place of the first scene, and `SpeedTest` leaves out
one part of the picture after another (the list is `PARTS` in `tools/headset/cost.gd`). It holds the picture's quality higher than the chip can
keep up with, so the length of a frame is the chip's own time.

`tour.gd` can also press the Play tab's settings and buttons on the way: `--tour=setting_play_area=small:5,play:120`.

Lessons from doing it: a headset that restarted needs USB once before Wi-Fi works again. Don't take screenshots of one outside its boundary,
because they show the real room. Compare two versions one after the other on the same headset, because it gets slower as it warms up.

In the template itself these tools were tried on a computer only. In a game made from it, the same tools measured a Pico 4 Ultra.

## The graphics warm-up

The Compatibility renderer builds a material's shader the first time something with it is drawn, and on a headset
that build stops the picture: one game's first scene change stalled half a second, and another
fell to 18 fps for two seconds when it first drew its effects. Godot keeps what it built, so it is worst on the
first launch after an install, which in a classroom is every new build.

`ShaderWarmup` (`scripts/foundation/shader_warmup.gd`) fixes that. A few frames after the game starts, behind
the headset's black start-up fade, it draws one copy, a millimetre across, of every distinct mesh and material in
the game (hidden ones too), for three frames, then lets them go. It does it again a few frames after every change
of scene, for whatever is new. `main.gd` adds it on every machine with a screen; `--no-warmup` leaves it out. The
headset's log gets a line each time: `[warmup] 57 materials drawn once in 300 ms`.

What a game does:

- Build each scene's scenery in `Game.install_world`, hidden until its scene if you like: it is warmed at the start.
- Build something later (a prop that appears mid-scene): call `ShaderWarmup.again()` once it is built.
- Fade something with `GeometryInstance3D.transparency`: add the node to the group `ShaderWarmup.FADED`, because
  a see-through copy of a material is a different shader.
- Have materials that sit on no node until they're needed: give the node a `warm_materials()` method (and
  `warm_mesh()` for the mesh they go on), as `Classmates` does for the ghost and x-ray looks.

`tests/test_warmup.gd` checks it.
