# Adding your own art

The template runs with simple stand-ins made of rounded shapes, so it is free to share. A finished game wants better
art. This page says what to buy or make, and where each piece goes.

**Before you start:** art you buy may go inside your game, but its license almost never lets you hand the files out. A
public repository hands them out. So keep your game's repository **private** once bought art, or any Mixamo animation, is
in it. Files stay in Git's history after you delete them.

## What VRCORE uses

You don't need these. They are the packs VRCORE's own games are built with, so the sizes and styles fit.

| For | Pack | Where to buy it |
| --- | --- | --- |
| Students and characters | Synty Sidekick, Modern Civilians | [syntystore.com](https://syntystore.com/products/modern-civilians-sidekick-modular-characters) |
| The Avatar UI's buttons and frames | Synty INTERFACE, Modern Menus | [syntystore.com](https://syntystore.com/products/interface-modern-menus) |
| Animations for characters | Mixamo (free with an Adobe account) | mixamo.com |

Read each license yourself before you buy. They can change, and this page is not legal advice.

## The Avatar UI's buttons

Replace the pictures in `assets/interface/avatar_panel/`, keeping each file's name and about its shape:
`arrow_right`, `shade`, `confirm`, `backspace`, `tab`, `key`, `backdrop`, `bar_frame` and `portrait_frame` (all `.png`). Then
run `godot --headless --path . --import`. The panel stretches frames from their middle, so keep corners near the edges.

## The three guides

Each guide is a simple figure until there is a model for them.

1. Make or export a rigged character as a `.glb`: feet at the origin, facing +z, about 1.75 m tall, under 4 MB, textures
   1024 px at most.
2. Save it as `assets/guides/leader/leader.glb` (or `scientist/scientist.glb`, `builder/builder.glb`).
3. Give it animations with these names, in the same file: `idle_breathing` and `talk` (both needed), and any of
   `idle_look_around`, `talk_explain`, `talk_question`, `nod_yes`, `point`, `point_forward`, `thumbs_up`, `wave_both`,
   `clap` and `cheer`. A name that is missing is skipped. If your clips are a separate Godot `AnimationLibrary`, save it
   as `assets/guides/clips_leader.res`.
4. If you like, add a lighter model on the same skeleton as `leader_far.glb`. It is drawn from 9 m away.
5. Run the import again. The names over their heads and the colours of the name tags are at the top of
   `scripts/foundation/guides.gd`.

## The students

There are two ways.

**Whole characters (easier).** Give each student one of your own rigged characters. In `Game.install_player`, set
`Classmates.body_for` (which character a seat has) and `Classmates.make_body` (builds it). Name tags, shadows, ghosts and
the safety warnings go on working. `AvatarReach` bends the character's arms to the student's real hands
([building-blocks.md](building-blocks.md#characters-whose-arms-follow-the-player)). Every such character costs the
headset more than a stand-in, so measure a full class before you settle on it ([frame-rate.md](frame-rate.md)).

**Parts that mix (cheaper to draw, more work).** The stand-ins are 11 tops, 12 bottoms, 16 faces and 16 hairstyles, each a
small mesh in `assets/avatar/`. Replace any of them with a mesh of your own under the same name. What each mesh must hold is
written at the top of `tools/make_stand_in_avatars.gd`. Put its triangle count in `scripts/foundation/avatar_parts.gd`, and
`tests/test_classmates.gd` will say what a class of 40 costs.

To change only the stand-ins' shapes, edit `tools/make_stand_in_avatars.gd` and run it.

## Scenery

Put GLB models in `assets/models/` and build your scenes in `Game.install_world`. For a Synty pack, unzip it into
`assets/Synty/` (Git ignores that folder), run `godot --headless --path . -s tools/fix_synty_paths.gd` once, use the prefabs you want, and then run
`godot --headless --path . -s tools/synty_used.gd -- --add`, which adds only the pieces your game uses. Never put a pack's zip in Git.

## The typeface

Every word is in Outfit, a free typeface. To use another one, put its files in `assets/fonts/` and change the font paths in
`config/text_style.cfg`, `project.godot`, `scripts/foundation/ui_style.gd`, `scripts/foundation/text_style.gd` and
`scripts/foundation/avatar_panel.gd`. Set `UiStyle.CAP` to the new face's capital height, because letter sizes are worked out from it.

## Voices, sound and music

The template has no recordings. Subtitles show without them. [voices-music-sound.md](voices-music-sound.md) says how to record
lines and add music, and `assets/voice/voices.json` is where your own ElevenLabs voice ids go.

## The game's own pictures

`icon.svg`, `store/art.png` and `store/poster.png` are placeholders ([store/README.md](../store/README.md)).
