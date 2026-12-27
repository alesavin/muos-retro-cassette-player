# Retro Cassette Player

**Your music as cassette tapes, on a muOS handheld.** Every album becomes a
photo-real tape with its own look, and it plays in a portable cassette player: the keys
stay pressed down, the reels turn, and the tape winds from one reel to the
other as the album plays.

**[⬇ Download the latest release](https://github.com/alesavin/muos-retro-cassette-player/releases/latest)**:
a `.muxapp` for muOS 2606 and 2612, installed with the Archive Manager ([how to install](#install-on-a-device)).
From 0.4.0 on it can [update itself over Wi-Fi](#updating).

| Playing Midnight Synth | Playing a song from Backseat Summer |
| --- | --- |
| ![A photo-real mint cassette with a cream label and orange and red stripes in the player, the PLAY key of brushed aluminium pressed down](docs/deck.png) | ![A clear blue cassette playing: its reels, tape packs, guide rollers and the tape running round them show through the shell, above a slim label ending in a red and a blue bar](docs/deck-2.png) |
| **The box of tapes** | **Inside an album** |
| ![Library: albums as a stack of cassettes with their lengths, their right ends running off the screen, letter cards between them in the left margin, a green play sign beside Midnight Synth, the one in the player, Backseat Summer slid out, a long album name printed small enough to fit, and an album of over three hours](docs/library.png) | ![Inside Backseat Summer: its songs as clear blue tapes, a green play sign beside Ice Cream Truck, the one playing](docs/album.png) |

The handheld's own screen bezel acts as the player body, so the cassette
fills the screen, and the transport keys sit on the bottom edge, right above
the shoulder buttons. The cassettes, the keys and the tape head are rendered
in 3D. There are no on-screen icons or overlays, apart from a
small battery line between the keys: you can tell what the player is doing
the way you would with a real one, from the keys that are pressed down, the
turning reels, how much tape is on each reel and the play head against the
tape. The layout is made for the Anbernic RG34XXSP (720×480); other screens
get black bars.

Each tape's shell, label paper, stripes, handwriting and ink come from its
album's name, and the cassette in the player matches its spine in the box.

Built with [LÖVE](https://love2d.org) 11.x (Lua). The app's folder and package
are named `RetroCassette`, so a new version installs over the earlier one.

## How it works

- **A folder is one side of a tape.** Its songs are recorded one after another
  with a few seconds of blank tape between them. The reels show how far you are
  through the whole album, and between them the window shows the time played
  (white) and remaining (amber) on the side, which helps most with long mixes.
  Marks in the window count the minutes, or the hours on a side of two hours and more.
- **The library is a box of tapes.** Each album folder, and each song inside
  one, is a cassette in a stack, seen at its real proportions with its top edge
  and paper strip towards you; its right end runs off the screen. The
  total length of each folder in view, every song under it at any depth,
  fills in on its spine, the chosen one first; the folders inside it and their
  songs are measured on the way, so opening it shows their lengths at once. A
  song in a folder shows its number and length.
- **A song loose at the top of `MUSIC` is a single:** a tape of its own, with
  its own look, that plays just that song.
- **The music keeps playing while you browse.** EJECT (L2) goes from the
  player to the box and back. A green play sign beside a tape marks the one in
  the player, and inside its album the song playing. PLAY on that tape goes
  back to the player without starting over; PLAY on another one swaps the tape.
- **The tape stays in when you close the app.** Next time the player opens with
  it, paused where you stopped; PLAY carries on. The place is also noted every
  half a minute, so switching the handheld off loses little. A tape that has
  run to its end isn't put back.
- **Every tape has its own look**, chosen from its folder's name: shell colour,
  label paper, stripes, the handwriting or typeface of the title and the ink.
  The cassette in the player matches its spine in the box. Clear shells show
  the reels, the rollers and the tape running round them.
- **The label** shows the song under the head, the folder (album or artist) name
  and, on solid shells, the size of tape the side would need, from C46 up.
- **The keys stay down** like real ones. PLAY stays down while playing, sits
  half-way while paused, and FF or REW stays down while winding. They pop up
  with a clunk at the end of the tape.
- **Volume** is the device's own volume buttons.
- **A long box shows where you are:** the box label names the letter you're
  in and a pencil note says "40 of 87", and A–Z cards stand between the
  tapes, in the left margin, where each letter starts.
- **Two cards** show up as **SD1 · MUSIC** and **SD2 · MUSIC**.
- **Loading:** songs load in the background, so the screen never freezes;
  while a big file loads, PLAY sinks and the head rises like a motor
  starting. The next song is read ahead. Song lengths come from file headers,
  so even hour-long mixes don't have to be loaded to measure them. A song too
  big for the free memory is skipped like an unreadable file instead of
  crashing the app.
- **Battery:** a short line between EJECT and PLAY on both screens. Its
  length is the charge; it is green, then yellow below 45% and red below 20%.
  While charging, a bright segment runs along it.
- **The version** is pencilled small in the library's top-right corner.
- **Updates, only when you ask:** every 15 seconds the library's hint rolls up
  to "START check update" for 4 seconds. See [Updating](#updating).
- **The screen stays on** while the app runs.

MP3, OGG, FLAC and WAV are supported.

## Controls

The four keys along the bottom of the screen are the shoulder buttons, in the
order they sit on the RG34XXSP hinge (L1 L2 on the left, R2 R1 on the right):

| Button | Key | Stopped | Playing |
| --- | --- | --- | --- |
| L1 | REW | Rewinds until STOP or the start of the tape | Tap: back to the start of this song (or the previous one in its first 3 s). Hold: review, the tape runs back muted, faster the longer you hold |
| L2 | EJECT | Goes to the library; the tape stays in | Goes to the library; the music keeps playing |
| R2 | PLAY/PAUSE | Plays | Pauses; press again to carry on |
| R1 | FF | Fast-forwards until STOP or the end of the tape | Tap: wind to the next song (music sensor). Hold: cue, the tape plays fast and high-pitched; after 2 s it winds at 10x, after 3 s at 30x and after 4 s at 120x (muted) |

A works as PLAY and B as EJECT; the keys show these twins in small print. D-pad left / right jumps straight to the
previous / next song (with a short whir of the reels), while L1 / R1 stay
real REW / FF.

The library shows the same keys along the bottom, with each key's twin
printed on it:

| Button | Twin | Library |
| --- | --- | --- |
| D-pad up/down | | Previous / next tape |
| L1 / R1 | | Among albums: jump to the previous / next letter. Among songs: a pile of tapes back / forward |
| R2 (PLAY) | A | Put the tape in and play: an album from its first song, a song from that song. On the tape already in the player: back to the player |
| L2 (EJECT) | B | Back to the player while a tape is in it; otherwise back up a folder |
| D-pad left | | Back up a folder |
| D-pad right | | Open an album to see its songs |
| START | | Check for a new version (A updates, B says no) |

Select + Start or the Menu button quits.

On a desktop: arrows, Z = A, X = B, A/S/D/F = L1/L2/R2/R1, Tab = Select,
Space = Start, Esc = quit.

## Where to put music

Put a `MUSIC` folder at the top of an SD card, with one folder per album.
Songs put straight into `MUSIC` play as singles, one song per tape. The
app asks muOS where the SD cards are mounted and shows each card's `MUSIC`
folder that exists (usually `/mnt/mmc/MUSIC` on SD1 and `/mnt/sdcard/MUSIC` on SD2; with both, the top level shows them as **SD1 · MUSIC** and **SD2 · MUSIC**).

> **Switch the device off before taking an SD card out** to add music. muOS
> sets up its storage when it starts, so a card pulled out and put back while
> the device is on isn't picked up again, and Retro Cassette Player (which is
> installed on the card) won't start until you restart the device.

Set `RC_MUSIC_DIR` to use a different folder.

## Install on a device

Made for muOS 2606 (Andromeda) and 2612 (Supernova). On 2612 use 0.4.2 or later;
older versions don't start there.

1. Download `RetroCassette-<version>.muxapp` from the [Releases](https://github.com/alesavin/muos-retro-cassette-player/releases) page (what changed is in [CHANGELOG.md](CHANGELOG.md)), or build it with `scripts/package.sh <version>`.
2. Copy the `.muxapp` to the `ARCHIVE` folder at the top of the SD card
   (`SD1/ARCHIVE/`) and install it with Applications → Archive Manager.
3. Start **Retro Cassette Player** from the Applications menu.

### Updating

From 0.4.0 on, the app updates itself over Wi-Fi, but only when you ask: in
the library press **START**. If a newer release exists, the hint between the
keys shows your version and the new one, then "A update · B no". **A**
downloads it (the hint counts the percent), checks it against the release's
sha256, installs it and restarts the app. Settings are kept, and if the new
version doesn't start the old one comes back. Without Wi-Fi the hint says
"offline", then "install by hand": install the new `.muxapp` as above.
Versions before 0.4.0 can't update themselves, so install 0.4.0 or later by
hand once. The same goes for 0.4.0 and 0.4.1 on muOS 2612: they don't start
there, so install 0.4.2 or later by hand.

The app runs on the LÖVE runtime that muOS ships for its built-in apps such as
2048 Plus, so nothing extra needs installing. A runtime copied into
`RetroCassette/bin/` takes priority (see [RetroCassette/bin/README.md](RetroCassette/bin/README.md)).
While the app is open the device won't go to sleep, so music keeps playing.
Output from the app goes to `RetroCassette/data/log.txt`, updates are noted in
`RetroCassette/data/update-log.txt`, and settings are kept in `RetroCassette/data/`.

> **Hardware:** the app, START and the Wi-Fi update have been run on a muOS
> 2606 device, and the app on an RG34XXSP with muOS 2612. L2/R2 are read as analog triggers, and A/B can come out swapped
> depending on the device's controller mapping.

## Develop on a desktop

```sh
RC_MUSIC_DIR=~/Music love RetroCassette/game
```

Checks:

```sh
luajit tests/run.lua       # file listing, browser, styles, tape timeline, transport logic and updates (with the launcher's swap and start), LÖVE stubbed out
scripts/screenshots.sh     # runs the real app headless and saves screenshots (needs love, xvfb-run, python3)
```

## Layout

```
RetroCassette/            what gets installed on the device
  mux_launch.sh           muOS launcher (ICON / GRID headers); installs a downloaded update
  version.txt             the version, written by package.sh (not in the repo)
  mux_lang.ini            name and help text for the Applications menu
  glyph/retrocassette.svg icon for the Applications menu
  game/                   LÖVE project
    main.lua              screens and button handling
    lib/walkman.lua       draws the player: the cassette from its pictures, the tape, head and keys
    lib/real.lua          the cassette's real sizes and its pictures (assets/real)
    lib/labels.lua        prints the paper labels in each tape's style
    lib/deck.lua          transport: latching keys, pause, cue/review, music sensor, audio
    lib/tape.lua          tape timeline: songs and gaps on one side
    lib/durations.lua     reads song lengths on a background thread
    lib/lengths.lua       total lengths of the folders in view
    lib/browser.lua       folder navigation
    lib/library_view.lua  the box of tapes
    lib/style.lua         a tape's look from a hash of its name
    lib/tapeart.lua       label colours and stripes
    lib/fonts.lua         label fonts (assets/fonts, free licences)
    lib/frame.lua         frame pacing
    lib/keys.lua          the transport keys, shared by player and library
    lib/battery.lua       the battery line (charge from sysfs)
    lib/loader.lua        reads songs on a background thread, 1 MB at a time
    lib/memory.lua        checks a song fits in the free memory
    lib/probe.lua         song lengths from file headers
    lib/fs.lua            SD card access (find / io.open)
    lib/input.lua         gamepad + keyboard to actions, key repeat
    lib/sfx.lua           generated hiss, winding whir and key clunk
    lib/settings.lua      settings files (last folder, the tape in the player and where it is)
    lib/update.lua        checks GitHub releases and downloads an update (START, then A)
    lib/scaler.lua        720x480 canvas scaled to the screen
scripts/                  package.sh, screenshots.sh, changelog.sh (release notes)
tests/run.lua             headless tests
tests/update_swap.sh      the launcher's update swap and rollback, with a fake LÖVE
tests/launch.sh           the launcher's start on muOS 2606 and 2612, with a fake LÖVE
.github/workflows/        Test (every pull request) and Release (builds the .muxapp, notes from CHANGELOG.md)
CHANGELOG.md              a few bullets per release, copied into the GitHub release
tools/                    screenshot harness, test music generator, and the pictures: pictures.py (cassettes,
                          from the Android app's renders), render_parts.py (keys) and render_head.py (tape head), both with Blender
```

## Ideas for later

- Read ID3/Vorbis tags for the label
- Remember where every tape was stopped, not only the one in the player
- Side B: flip the tape to play the folder in reverse

## Licence

Copyright (C) 2026 Alex Savin

Retro Cassette Player is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License, version 3, as published
by the Free Software Foundation. It is distributed in the hope that it will be
useful, but WITHOUT ANY WARRANTY; see [LICENSE](LICENSE) for details.
This also applies to all earlier versions (0.1.0 to 0.3.2), which were
published before the LICENSE file was added.

The bundled label fonts keep their own licences (SIL Open Font Licence and
Apache 2.0) and are by Font Diner, Indian Type Foundry, Astigmatic, Vernon
Adams, Kalapi Gajjar, Cyreal and Peter Hull; see
[RetroCassette/game/assets/fonts](RetroCassette/game/assets/fonts).
