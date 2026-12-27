# Retro Cassette Player

A cassette-style music player for muOS handhelds, written in Lua for LÖVE 11.x.
See README.md for features, controls and layout.

Design rule: the deck screen shows only a physical player. State is shown by
parts of the player (latched keys, reels, tape packs, head, the
cassette label), never by icons, text readouts or overlays. The one exception
is the battery line in the key row (`lib/battery.lua`), the same on both screens. A tape's look comes
from `lib/style.lua` (hash of its folder name) and must match between its
library spine and the cassette in the player.

## Design principles

- Minimal and photo-real: the fewest parts, only what a real player shows (check photos), in real proportions, materials and colours. Nothing invented.
- Nothing jumps: text keeps its size and place when data arrives or things move.
- Sample data is as in real life: albums of 35 to 60 minutes with 9 to 12 songs, beside the odd long mix.
- Real life fits: long and Cyrillic names, songs over 1 h, albums over 3 h, many albums on one letter. Titles shrink to 80%, then end in "...". Cover each such case with a test and a screenshot.
- Design questions: four rendered options on the README's own screens, one recommended.
- Before delivering: tests pass, screenshots looked at, the README's pictures retaken, README, this file and the changelog up to date, a new test build. Merge and release only when the user says so.

## Commands

- `luajit tests/run.lua`: headless tests (LÖVE APIs are stubbed). Run after any change to `fs`, `browser`, `style`, `tape`, `deck`, `walkman`, `update` or `mux_launch.sh` (it also runs `tests/update_swap.sh`, the launcher's update swap and rollback, and `tests/launch.sh`, its start on each muOS version).
- `scripts/screenshots.sh`: runs the real app under xvfb with scripted input and writes PNGs to `~/.local/share/love/rc-harness/`. Look at them after any drawing change. The README's four pictures (`docs/`) are its `readme-*.png`, taken as one story; copy all four together. Its `long-*.png` show albums and songs of an hour and more: check the window and the lengths there too.
- `python3 tools/pictures.py <android checkout>` (needs pillow, numpy), `python3.11 tools/render_parts.py <android checkout>` (the keys) and `python3.11 tools/render_head.py <android checkout>` (the tape head; both need `pip install bpy pillow`, under a minute each): make the pictures in `RetroCassette/game/assets/real` again. Take the screenshots after.
- `scripts/package.sh <version>`: builds `dist/RetroCassette-<version>.muxapp`.
- `scripts/changelog.sh <version>`: prints that version's bullets from `CHANGELOG.md`; the Release workflow puts them at the top of the GitHub release and stops if they're missing.
- Syntax check: `for f in $(find RetroCassette tests tools -name '*.lua'); do luajit -bl "$f" >/dev/null; done`

## Conventions

- Code must run on LuaJIT (Lua 5.1): no `//`, bitwise operators or other Lua 5.3+ features.
- Tabs for indentation.
- All drawing happens on the 720x480 canvas from `lib/scaler.lua` (the RG34XXSP screen); use canvas coordinates, never the window size.
- `love.filesystem` can't see the SD cards. Use `lib/fs.lua` (shell `find`, `io.open`) for music; any new shell command there must quote paths with its `quote` helper.
- Pass file names through `ui.safe` before printing; they may not be valid UTF-8.
- Keyboard and gamepad buttons map to the same action names in `lib/input.lua`; screens only handle actions.
- The screen is only redrawn when something moves or changed (`lib/frame.lua`), to keep the device cool; otherwise the last frame is re-presented ~10 times a second, which muOS needs to draw its volume overlay. A state change that doesn't come from a button press must call `Frame.invalidate()`, and anything animated must report itself through the screen's `isMoving()`.
- Cassettes, keys and head are pictures in `assets/real`, drawn pixel for pixel on the canvas through `lib/real.lua` (sizes in millimetres; the same numbers in the tools). Don't edit the pictures: make them again with `tools/pictures.py` (from a checkout of `alesavin/android-retro-cassette-player`) or `tools/render_parts.py` and `tools/render_head.py` (Blender). Labels aren't in them: `lib/labels.lua` prints them.
- Load fonts through `lib/fonts.lua`, never `love.graphics.newFont` directly.
- Never read a whole song file into a Lua string: LÖVE 11 already holds a playing song whole. Songs load through `lib/loader.lua` (1 MB pieces into one LÖVE buffer, on a thread) after `lib/memory.lua` says they fit; lengths come from `lib/probe.lua` (headers only).
- Before anything is added to the repo (commit, push, PR, release), check it for sensitive info and leaks: secrets, private emails, personal paths, picture metadata. Stop and tell the user if you find any.
- Don't commit LÖVE binaries (`RetroCassette/bin/`) or `RetroCassette/data/`.
- Updates: `lib/update.lua` only checks when START is pressed in the library, and only installs after A. It unpacks into `data/update/new` and quits with code 42; `mux_launch.sh` swaps the folders and keeps the old one in `data/previous` until the new one has started. All update text lives in the library's hint between the keys.
- Releases: before releasing a version, add a `## <version>` section to the top of `CHANGELOG.md` with a few short bullets of what changed since the previous release (laconic, user-facing). The rest of the release text lives in `.github/workflows/release.yml`.
- Never rename the `RetroCassette` folder or package: muOS identifies the app by its folder, so a new name installs a second copy beside the old one. The displayed name lives in `mux_lang.ini`.
