# Many scenes, each student at their own pace (the Journey kit)

Use this kit for a game where each student walks through several scenes when they are ready, with hallways between
them, and finds, pulls apart and sorts things in each one. A game of six scenes
and five hallways was built this way. A new scene is mostly **one file of lists**.

A game where the whole class moves together doesn't need it. Leave it off and nothing changes.

## Try it

    godot --path . -- --role=local --journey

The small example (`scripts/game/example/`) has a lobby, two scenes and a hallway that makes the student half their
size. Its toys are built in code, so it needs no art.

    xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/journey_shots.gd -- pictures --core-no-desktop
    godot --headless --path . -s tools/journey_check.gd -- --verbose

The first takes pictures of every place. The second looks for mistakes and plays every activity (below).

## Turn it on in a new game

1. In `scripts/game/game.gd`, set `JOURNEY := true`, and in `journey()` call your own list in place of
   `JourneyExample.setup()`.
2. Write the list of places, in walking order (`Journey.setup`; every key is explained at the top of
   `scripts/journey/journey.gd`).
3. Write a plan for each scene (next section).
4. In `game.json`: one scene button for the lobby and for each scene (`tools/journey_check.gd` finds a button that
   leads nowhere), an On/Off setting for each track, and take out the `play_area` setting, because every place uses
   the whole gym.
5. Copy the checks you need for anything special into `play_through()` (last section).

The kit needs the whole gym: its hallways are longer than a 6 x 6 m or 9 x 9 m floor, so leave `PLAY_AREA` on `large`
(`tools/journey_check.gd` says so if it isn't). The starter example may stay. It never runs in a Journey game, and the
template's own tests use it.

## A scene is a plan

A plan is a script that extends `ScenePlan` and holds only lists. `scripts/game/example/meadow_plan.gd` is a whole
scene in about 35 lines. From the lists the kit makes:

- each student's own copy of every mover, piece and take-apart set, the grabbing, the pulling apart, the throwing and
  the floating home;
- each station's sign, with the next step, a count, a hint after a wrong try and a finish;
- the dotted line from a held piece to its station;
- the marks each student earns, what is sent to Student Analytics, the teacher's report and the simulated students;
- the door that opens after the first jobs, and the scene's achievement;
- plain scenery (boxes for tables, posts for stands), so the scene can be played before any art is made.

Places are written in metres on the floor plan: x from the west wall (0 to 12), y from the south wall (0 to 18).

**Then dress it.** Write a script that extends `JourneyWorld`, and swap the plain table, stand and doorway for real
pieces (`make_table`, `make_stand`, `make_doorway`, `make_solid`), and add the scenery in `build()`. A hallway extends
`JourneyHall` with its own walls (`make_wall`) and things beside the path (`dress`).

**Then add what is special.** Something the lists can't say (a microscope, a flood, a meter) goes in a script that
extends `SceneKit`. The hooks are at the bottom of `scripts/journey/scene_kit.gd`.

## One floor for every place

Every scene and hallway stands on the same real floor, and students in different scenes walk it at the same time.

- Every scene is entered at the south middle and left at the north middle. Every hallway walks the same 27 m path.
  Keep these and the doors always line up.
- Nothing solid may stand in the hallway's path, or where people in another scene stand. The easiest way is to put
  every scene's tables on the same spots along the walls.
- A classmate in another place is a gold ghost, so nobody bumps into a real person.
- Leave a table's worth of space round each station, and spread stations along the walls. 40 students need the room.

## Hallways that change size

The row's `"smaller"` says how many times smaller the student is at the far end (0.2 makes them five times bigger).
`HallWalk` keeps the walls from ever being seen to snap from one size to another. Both rules matter:

- The size follows the student's own steps and holds when they stand. People walking across a virtual room that grew
  four times bigger almost never noticed ([Glennerster and others,
  2006](https://pubmed.ncbi.nlm.nih.gov/16488879/)).
- It moves a little every frame, never in ticks. A sudden change is seen from about 0.15 percent
  ([Saeedpour-Parizi and others, 2024](https://doi.org/10.1109/tvcg.2024.3372075)).

A thing with a size limit spreads its growing over the whole walk (`grows(node, most)`), so it never stops dead half
way. These studies were read as summaries, and they scaled the room about the person's eyes; our walls stay on the
real floor. Treat them as a guide.

## Models

- **To carry:** any GLB or prefab, by its path.
- **To pull apart:** a GLB with one node for each part, and a `<name>.parts.json` beside it with each part's label,
  one fact and which way it moves. The head faces +z.
- **To animate:** a `<name>.anim.json` beside it (`PartMotion`). You make these
  yourself: for every frame, each part's place and turn (`scripts/journey/part_motion.gd` says the format).
- **One colour sheet for all of a game's own models** (`ModelKit.sheet`), so the headset draws a scene of them cheaply.
- Before the model is ready, `"make:<name>"` uses one built in code.

## Light, shadows, sound and music

- `SceneLight` has ready moods: morning, day, shade, cave, mist and night. Add your own to `SceneLight.moods`. A
  hallway's light turns into the next scene's as the student walks.
- `GroundShade` draws each scene's soft ground shadows once, before the student arrives. Hallways get none, because
  their walls grow. `GroundBlobs` puts a soft shadow under things that move.
- `GameSounds` plays `assets/sfx/<name>.ogg`. The kit asks for `catch`, `pull_apart`, `float_home`, `click_in`,
  `not_quite`, `bounce`, `door_open` and `achievement`, and stays silent where a file is missing.
- `SceneMusic` lets the place's own sounds play alone first, then fades the music in, and rests between plays.

## What the check finds

`tools/journey_check.gd` runs in `tools/check.sh`. It looks for the mistakes that took headset playtests to find:

| It checks | So that |
| --- | --- |
| Names, slots, parts and models fit together | Nothing in a list points at something missing |
| Things wait 0.5 to 1.3 m up | A child can reach them |
| Paths stay on the floor and out of solid things, turn smoothly and touch the ground | No animal clips, spins or floats |
| No solid thing where people in another place stand, or in the hallway | Nobody's ghost stands inside a table |
| 40 simulated students spread out | No pile-ups at one station |
| No sign covers another, nothing hangs at head height or over a table | Everything can be read and reached |
| Every activity played to its finish, wrong tries first | A wrong try shows a hint, a right one counts, every sign finishes and the door opens |

A scene with a special activity says how it is finished in its kit's `play_through(walk)`, using `walk.right()`,
`walk.wrong()`, `walk.apart()`, `walk.hand()` and `walk.wait()`. Scenery that is meant to hang at head height gets
`set_meta("ok_overhead", true)`.

The check can't judge looks, comfort or frame rate. Look at the pictures, then try it on a headset.
