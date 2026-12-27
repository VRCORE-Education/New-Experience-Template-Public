# Store pictures

Pictures for Core Launcher and the store, kept out of the game itself (the `.gdignore` file tells Godot not to
import them, so they add nothing to the headset build).

| File | Size | Used for |
|---|---|---|
| `art.png` | 1536 x 1024 (3 x 2) | The Library tile in Core Launcher. `tools/build-core.sh` copies it beside the APK as `art.png`, for the Developer tab in Core Portal or a signed games list. |
| `poster.png` | 1024 x 1384 (portrait) | The poster: the store listing, the upload page and printed material. |

**These two are placeholders** (a blue sky, the gym floor's outline and the words "New Experience"). A new game
replaces both with its own pictures, the same names and the same shapes. Keep the main subject away from the
edges, since the Library tile is shown with rounded corners and a title over its bottom part. The game's owner provides or
approves the final art; image generation is a paid service, so ask first.

The game's icon on the headset is `icon.svg` at the top of the repo, a placeholder too.
