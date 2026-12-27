# Best practices for a whole class in one gym

What the games this template came out of have learned, from classes, playtests and real headsets. Most of it is already built
in; the rest is a rule to build by.

## 1. Headset and OpenXR setup

- **Godot 4.7.2, Compatibility renderer, OpenXR on Android only.** The editor and laptop run without XR; the
  Android build turns it on (`project.godot`, `[xr]`).
- **The room ("stage") reference space** (`openxr/reference_space=1`), so the world stays put across restarts. It
  needs a room-scale boundary on every headset; `RoomCheck` tells the student in the headset if it's missing, too
  small or the floor height is wrong.
- **One OpenXR loader per export preset**: Pico for Pico 4 Ultra and Core Launcher, Khronos for HTC.
  `tests/test_headsets.gd` checks every preset has exactly one and that the action map binds every button the game
  reads on every controller.
- **Pointers use the aim pose** (`CoreAim.of`), not the grip pose, so they point right on every headset.
- **Ask for 90 Hz and let the Core SDK tune quality** (`Core.graphics`): it lowers detail to hold the frame rate and
  raises it when there's room. Render scale stays 1.0. Per-vertex lighting, MSAA 2x, foveation on, no real-time
  shadows, textures capped at 1024 px on import. (`[performance] refresh_rate` in `config/game.cfg` can drop it to 72 if a game ever needs to.)
- **Split the APK from the art**: Core Launcher builds ship the code as an APK and the art as a content pack
  (`tools/build-core.sh`), so art can update without reinstalling.

## 2. Multiplayer networking

- **Under Core Launcher there is no host.** Every headset runs the same rules over the console's group log, in fixed
  100 ms steps on the console's clock. A headset that crashes reads the log back and lands where the class is, dark
  until it has caught up. This is why everything in `Sim` and each `SimSystem` must be **deterministic**: no local
  clock, no frame length, no `randf()` (use `sim.rng("name")`), and every system added in the same order everywhere.
- **Prove they agreed.** Each headset writes a digest of the shared state every 30 s of class time;
  `node tools/sync_report.js` compares the files after a test.
- **Events small and few** (under 4 KB): everything posted goes to every headset. Positions are not events: they
  travel as presence, 10 times a second, drawn smoothly between updates.
- **The laptop path** (desktop tests) uses the laptop as an ENet server with a per-game discovery shout, so
  two games on one Wi-Fi never join each other's laptop. Ours is `NEX1` on ports 7400/7401.
- **Simulated students** (`--bots=N`) walk the gym and type names like real ones, for load tests without 40 headsets.
- **Names stay private**: a student's name never goes in an event or log line.

## 3. Shared-space alignment (the gym)

- **One frame for the whole class**: the origin is the middle of the gym floor, x across the 12 m side, z along the
  18 m side, and -z is the front wall.
- **Core Launcher's shared map** places every headset (the usual way). Without it, **the boundary rectangle**: each
  headset fits a rectangle to its boundary, its centre is the gym's centre and its long side points to the front.
- **No student can line up on their own**: one wrong floor walks students into
  each other. Until a headset is lined up, a big board says to stay put and ask the teacher (`AlignPrompt`), and the
  laptop spots two headsets standing inside each other (`AlignWatch`).
- **Recentring**: holding the headset's home button turns its tracking space; the rig measures the jump and keeps
  the floor where it was. When the headset
  wakes from a pause, the "before" pose is stale, so the rig refits from the boundary instead of trusting it. Logs
  showed this dragging students 2 to 6 m off.

## 4. The player rig

- **Physical walking and turning only.** Nothing in the base moves a student across the floor.
- **Hands** are CC0 skinned hands from Godot XR Tools on the grip pose; the fingers follow grip and trigger, and a
  game can pick a grip pose that fits what's held (`HandModel.grip_for`).
- **Comfort**: every shader fixed in the world, nothing stuck to the head except the wrist and fades, fades never
  shorter than 0.35 s.
- **Classmates are always visible** through virtual walls (the x-ray pass), because the people are real. Name tags
  show first name and last initial.
- **Safety** (`Proximity`): a glow, a floor ring, a buzz and a soft knock when a classmate is close and closing, or
  on a path that meets yours within 1.2 s. With 40 students in 216 square metres (about 5.4 square metres each) this matters a lot.
- **The wrist** shows the seat number in plain words, alignment, the teacher's Buzz, and fps on B or Y.

## 5. Grabbing

- **Generous reach** (12 cm from a thing's edge): children's hands are small and their grabs quick.
- **Hysteresis**: the hand closes past 60% grip and opens below 35%, so a wobbly squeeze never drops a thing.
- **Show what's in reach**: a soft glow and a faint tick before squeezing, a buzz when it's in hand.
- **Let go and it falls straight down** onto the table or floor under it, upright, turned the way it was let go.
- **Shared by default**: who holds what and where it was put down is part of the class's rules (`GrabSystem`), so
  every student sees the same apple in the same hand. The first grab in the log wins; the other headset gives it up.
  Each student can have their own copy instead, with `shared = false`.
- **Within a child's reach**: things to pick up between about 0.5 and 1.3 m off the floor.

## 6. Performance

- **Judge by what the headset draws** (triangles and draw calls), and by the real headset's frame rate per scene,
  not desktop numbers. Classmates need a real share of the budget. The template's kid avatars
  are drawn a MultiMesh per part variant, with the far avatar past 6 m and no x-ray on the legs, to keep 40 at
  about 80 draw calls (`tests/test_classmates.gd`).
- **Measure it on the headset**: `bash tools/headset/fps-test.sh pico --wifi IP` takes a real headset through every
  scene and says PASS or FAIL for each against 90 fps. The graphics warm-up (`ShaderWarmup`) stops the freeze
  a headset gets the first time it draws a new material. Both in [frame-rate.md](frame-rate.md).
- **Keep the world lean**: the sky is drawn per vertex, because a per-pixel one cost the Pico 1.7 ms.
  Merge static pieces, and keep headset textures at 1024 px (2048 only for a hero piece).
  Set the cap in each texture's `.import` (`process/size_limit`): normal maps 512 (the headsets light per vertex, so
  they barely show), most sheets 1024, 2048 for a sheet with painted signs or words. This took
  one game's download from 270 MB to 79 MB. `tools/texture_check.gd` films every textured mesh close up at
  a child's eye height: run it before and after a change and compare the pictures.
- **Bought art**: copy in only the pieces the game uses, lowercase paths, never the zips, repo private
  ([adding-your-art.md](adding-your-art.md)).

## 7. Design rules

- No multiple choice, point-and-click or anything better done on paper: students pick up, carry, walk and use their
  bodies ("carry your answer").
- NPCs stay outside the play area, so nobody walks into a virtual person where a real one might be.
- No alarm red in the UI; the players are children.
- Students pick avatars, never customise them; every pairing must look good.
- Every Core Launcher game has an Avatar UI and no quit-to-home option.

## What a game of many scenes taught

**Activities**

- Every activity has a clear next step, a hint after a wrong try and a clear finish on its own sign. Without them
  students stood at a station not knowing whether they were done.
- Play every activity to its end with a script, wrong tries first, after every change. A piece with the wrong name once
  made a station that could never finish, and nobody saw it by looking. (`tools/journey_check.gd`)
- A piece says what it is in a short label over it, and a dotted line on the floor shows which station it goes to,
  never which spot is right.
- A thrown thing flies, bounces, rests and then floats back. A carried part turns with the hand.
- The way on glows gold when it opens. No floor arrows. In a hallway, the door you came through stands behind you.

**Space and scenery**

- Draw one floor plan for all scenes and hallways before building any of them ([journey.md](journey.md)).
- Nothing hangs over a table or at head height, and signs never cover each other.
- Animals touch the ground, never pass through anything, turn round over a moment and stay within reach. A walking clip
  plays at the speed the animal really moves, or its feet slide.
- Check animals and plants against real photos, and repeat the three passes (accuracy, natural shapes, graphics) until
  one finds nothing.
- A thing timed by the class's clock runs on by itself and is only nudged towards the clock. Waiting for each message
  made butterflies stop and jump.
- Change a student's size only while they walk, a little every frame.

**Words, voices and sound**

- A label of four words or more goes on two or more short lines, and signs turn to the reader.
- The name keyboard starts empty, has no space key, takes a first name only, and opens to the side of the character
  that was touched, not in front of it. It is built while the game loads: building it on the spot froze the picture
  for 0.4 s.
- Score each spoken line from 1 to 10 for what it teaches, keep 7 and up, and record only what the owner approved.
- Sounds made from numbers in code tend to hiss. Use made effects or real recordings, with their credits written down.
- A place's own sounds play alone for 25 to 45 seconds before its music fades in, and the music rests between plays.

**Frame rate** (more in [frame-rate.md](frame-rate.md))

- Leaves were nearly the whole cost, not the number of triangles: the headset painted each dot 9 to 13 times. Look for
  see-through and cut-out things in front of each other first.
- Measure one part at a time on the headset (`SpeedTest`) before changing anything, because the costly thing is easy to guess wrong.

**Making and shipping**

- Take the starter's words out on day one. "Pick up a block" stayed on students' wrists for weeks.
- Set every scene button and setting in the Play tab for the new game. Buttons left from the template led nowhere.
- A new kind of data file (`.json` beside a model) must be named in every export preset's `include_filter`, or the
  headset build leaves it out without a word.
- Bump the version for every upload: the console never takes the same one twice.

## What quick playtesting taught

What could become code is in [building-blocks.md](building-blocks.md), [teacher-board.md](teacher-board.md),
[room-screen.md](room-screen.md) and [frame-rate.md](frame-rate.md). The rest is a rule to build by.

### Start from the real room

For a game in one known room, or any floor that isn't a plain rectangle:

1. **Get the map first.** Core Launcher keeps each Pico map as a zip. `python3 -I tools/room_map.py MAP.zip --save` says how big the room is and
   where its corners are, before anything is designed. Measure one wall with a tape and compare.
2. **Check which way it faces.** The map also holds a middle and a direction chosen for the play space. Leaving them out turned the first
   headset build 83 degrees round and 3.7 m to the side. `room_map.py` works them out, and a map made again needs new numbers.
3. **Draw the floor plan on that outline** and have the owner agree to it before building. Everything inside the line can be walked,
   and real furniture stands behind it. So nothing in the game may ever invite somebody over the line, and a part of the room that only looks
   walkable has to stop looking so as they come near.
4. **Walk the edge before anyone plays.** One person in the headset, somebody beside them, slowly round the whole outline. Do it again after every new
   map.
5. A second size of floor comes from the same plan (`FloorPlan`), and each needs its own walk. Put nothing hard behind a door or a wall that moved.

### Play early and often, and keep the numbers on a menu

- Put it in headsets as soon as one round can be played. Most of what changed (too fast, too hard, too loud, buttons too small) showed
  there and in no test before it.
- Whoever tests should be able to change speeds, chances and waiting times on the spot: `TeacherNumbers` and `TeacherBoard`. Write what
  they settled on back into the code as the new starting value.
- On that menu off means off. A piece turned off by a tester must not come back by itself with the next round.
- After each playtest, write everything that was said into one numbered list, and tick an item only when it is in the game and checked.

### Keep the story, words, voices and art apart from the rules

- One game changed its name, story, voices and whole look after its rules worked, and hardly a rule had to change,
  because the rules never held a line of it. Words and recordings live in data files and the pictures on the walls in one list.
- Every piece of a new look can go back by itself with one word (`LookPieces`), so the owner can like nine of ten changes.
- When a look is replaced, keep the old one's files until the owner says they can go.
- A picture or sign that teaches a rule must be checked again each time that rule changes.

### The newest decision wins, and is written down

- Decisions change daily when people play daily. Write each one in the game's CLAUDE.md or docs with the name and the date, **in the place of** the
  one it replaces. Two rules that disagree cost more than a missing one.
- Mark what the owner decided and what was only the builder's choice, so that a choice nobody confirmed can be questioned later.
- Ask about a decision that can't be undone. For the rest, choose, say so, and carry on.

### After joining work from several places, compare line by line

- When two threads worked at once, one of them can hand over files from before the other's change. The join then takes the other's work out
  without any conflict, and **every check still passes**, because the checks went back too.
- So after each join, go through the difference to the last joined version (`git diff <last joined> --stat`, then every file that got shorter) and ask
  of each removed line who took it out and why.
- Keep one branch or `main` as the joined version, say which it is, and start every new piece from it.
- Move changes between games piece by piece, never by copying a whole folder: the other game may hold an older copy of a shared kit.

### Uploads and versions

- Every upload has its own new version number (`tools/bump-version.sh`) and its own folder for the files. A second build in the same folder is how
  an old one gets uploaded.
- All headsets and the laptop run the same version. Their messages change between versions, and mixed ones disagree without an error.
- Send the laptop's programs with `-server-spectator`, never `-server-window`. Core Launcher waits up to 45 seconds at each launch for a program it takes for a
  game server.
- Never print an upload key, put it in a file in Git, or paste it into a chat.
- Upload at the Development level until the owner says otherwise. Write down the version, the commit it was built from, and what nobody has tried
  in a headset yet.

### Smaller things

- Leaving a round has to put everything back. Each new variable in a system belongs in its `reset()`, and `tests/test_reset.gd` finds the ones that don't.
- Give each sound one meaning. A sound that means danger must never play for nothing beside the place it warns about, and most places need no sound.
- A caption near a wall or a character ends up inside it: give `WallLines` the game's walls.
- Lamps may flicker fast now and then, but never more than three flashes in a second.

## Left out on purpose

- **Teleporting, stick walking and stick turning.** In a shared gym the real people are where they really stand.
- **A seated mode.** The template is for walking.
- **Meta Quest.** The template's headsets are Pico 4 Ultra Enterprise and HTC Vive Focus 3 / Focus Vision. The OpenXR vendors
  plugin's own download has the Quest loader, if you want to add an export preset for it.

## Still to try on real headsets

- 40 headsets at once has not been run yet. The laptop path allows 40
  connections (`Net.MAX_PEERS`); under Core Launcher the console sets the limit. A first class-size test should
  watch frame rate with all 40 in view.
- The shared grabbing is tested headless (`tests/test_game.gd`) and on a laptop with 39 simulated students, not yet
  in headsets.
