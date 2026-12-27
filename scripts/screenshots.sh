#!/bin/sh
# Runs the app headless with scripted input and saves screenshots.
# Needs: love (11.x), xvfb-run, python3.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# A small library of made-up albums of real-life lengths, 35 minutes and up. Each song is a test tone whose length
# (2:30 to 5:50) comes from its name, so lengths look like real ones.
song() {
	SECS=$((150 + $(printf '%s' "$2" | cksum | cut -d' ' -f1) % 200))
	FREQ=$((220 + SECS % 3 * 110))
	python3 "$ROOT/tools/make_test_music.py" "$1" "$SECS" "$FREQ"
}

album() {
	DIR="$WORK/MUSIC/$1"
	shift
	mkdir -p "$DIR"
	N=0
	for SONG in "$@"; do
		N=$((N + 1))
		song "$DIR/$(printf '%02d' "$N") - $SONG.wav" "$SONG"
	done
}

album "After Hours Jazz Club" "Smoke Rings" "Blue Note Boulevard" "Last Call" "Velvet Rope" "Slow Elevator" "Two Olives" "Rain on Lenox" "Coat Check" "Closing Time"
album "Backseat Summer" "Sunburn" "Fireflies" "Windows Down" "Ice Cream Truck" "Mixtape for Anna" "County Fair" "Drive-In" "Popsicle Blue" "August Again" "Long Way Home"
album "Coastal Drive" "Morning Tide" "Salt and Sun" "Lighthouse" "Harbour Lights" "Pier 9" "Driftwood" "Seagulls" "Fog Signal" "Low Tide" "Last Ferry Home"
album "Garage Band Demos and Other Loud Mistakes" "Three Chords" "Feedback Loop" "Basement Tapes" "Broken String" "Neighbours" "Amp on Eleven" "Wrong Key" "One More Take" "Tape Hiss"
# Hour-long songs, so the README's box shows a long length beside a long name.
mkdir -p "$WORK/MUSIC/Kitchen Radio"
N=0
for SECS in 3904 4127 4218; do
	N=$((N + 1))
	python3 "$ROOT/tools/make_test_music.py" "$WORK/MUSIC/Kitchen Radio/0$N - Sunday $N.wav" "$SECS"
done
album "Midnight Synth" "Neon Rain" "Chrome Hearts" "Night Drive on the Neon Highway (Extended Version)" "Laser Grid" "Analog Dreams" "Arcade" "Satellite" "City of Glass" "Afterglow" "Power Down"
album "Road Trip Mixtape" "Open Road" "Gas Station Coffee" "Motel Sign" "Desert Radio" "Mile Marker" "State Line" "Diner Pie" "Flat Tyre" "Tail Lights"
album "Sunday Morning" "Slow Light" "Pancakes" "Window Seat" "Crossword" "Second Cup" "Church Bells" "Garden Chair" "Nap" "Leftovers"
album "Zero Gravity" "Liftoff" "Orbit" "Splashdown" "Mission Control" "Dark Side" "Airlock" "Star Chart" "Re-entry" "Moon Dust"
# Folders inside a folder: their songs count towards Garage Band Demos and Other Loud Mistakes' length.
mkdir -p "$WORK/MUSIC/Garage Band Demos and Other Loud Mistakes/Rehearsals/2019"
song "$WORK/MUSIC/Garage Band Demos and Other Loud Mistakes/Rehearsals/Warm Up.wav" "Warm Up"
song "$WORK/MUSIC/Garage Band Demos and Other Loud Mistakes/Rehearsals/2019/Take One.wav" "Take One"
song "$WORK/MUSIC/Garage Band Demos and Other Loud Mistakes/Rehearsals/2019/Take Two.wav" "Take Two"
# Two singles: songs loose at the top of MUSIC.
song "$WORK/MUSIC/Paper Planes.wav" "Paper Planes"
song "$WORK/MUSIC/Rooftop Summer.wav" "Rooftop Summer"

# Long ones, for a run of their own: a three-hour album of hour-long songs, an album
# just under two hours, and a five-hour single.
long() {
	mkdir -p "$(dirname "$WORK/LONG/MUSIC/$1")"
	python3 "$ROOT/tools/make_test_music.py" "$WORK/LONG/MUSIC/$1" "$2"
}
long "Night Sessions/01 - Doors Open (Live at the Harbour, Complete Set).wav" 3725
long "Night Sessions/02 - Second Set.wav" 3980
long "Night Sessions/03 - Until Sunrise.wav" 4210
long "Two Sides/01 - Side One.wav" 3500
long "Two Sides/02 - Side Two.wav" 3650
long "Rain on a Tent.wav" 18000
# Names as people have them.
for NAME in "Boards of Canada - Music Has the Right to Children" "Kind of Blue" \
	"Miles Davis - Kind of Blue (Legacy Edition) [2009 Remaster] [FLAC 24-96]" "Now That's What I Call Music! 47 (Disc 2)" \
	"Various Artists - Guardians of the Galaxy - Awesome Mix Vol. 1" "Кино - Группа крови (1988)"; do
	long "Very Long Names/$NAME/01 - Speak to Me - Breathe (In the Air) [2023 Remaster].wav" 3725
done

# A newer release to update to, served from a folder (curl reads file:// too).
mkdir -p "$WORK/app/game" "$WORK/srv/build/RetroCassette/game"
echo vX.Y.Z >"$WORK/app/version.txt" # what README screenshots show in the corner
echo "#!/bin/sh" >"$WORK/srv/build/RetroCassette/mux_launch.sh"
echo "-- new" >"$WORK/srv/build/RetroCassette/game/main.lua"
head -c 3000000 /dev/urandom >"$WORK/srv/build/RetroCassette/game/padding.bin"
(cd "$WORK/srv/build" && zip -qr ../new.muxapp RetroCassette)
SIZE=$(wc -c <"$WORK/srv/new.muxapp" | tr -d ' ')
printf '{"tag_name":"v9.9.9","assets":[{"size":%s,"browser_download_url":"file://%s"}]}' "$SIZE" "$WORK/srv/new.muxapp" >"$WORK/srv/latest.json"

OUT="${XDG_DATA_HOME:-$HOME/.local/share}/love/rc-harness"
rm -rf "$OUT"

# A battery at 70%, so the screenshots show the battery line.
echo 70 >"$WORK/capacity"
echo Discharging >"$WORK/status"

# RC_SD1_MOUNT: show the test folder as if it were on the first SD card.
run() { # run WHICH MUSIC-PARENT
	GAME="$ROOT/RetroCassette/game" RC_HARNESS_AGAIN="$1" RC_MUSIC_DIR="$2/MUSIC" RC_SD1_MOUNT="$2" RC_BATTERY_CAPACITY="$WORK/capacity" ALSOFT_DRIVERS=null \
		RC_APP_DIR="$WORK/app" RC_UPDATE_API="file://$WORK/srv/latest.json" \
		xvfb-run -a -s "-screen 0 720x480x24" love "$ROOT/tools/harness" 2>&1 | grep -v '^ALSA' || true
}

# The long tapes, beside the others, with settings of their own.
XDG_DATA_HOME="$WORK/data" run long "$WORK/LONG" &
# Twice: the second start finds the first one's tape still in.
run "" "$WORK"
run 1 "$WORK"
wait
cp "$WORK"/data/love/rc-harness/long-*.png "$OUT"

ls "$OUT"/*.png
