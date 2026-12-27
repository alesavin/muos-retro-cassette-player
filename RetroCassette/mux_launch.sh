#!/bin/sh
# HELP: Retro Cassette Player - a music player drawn as a cassette. Put music in a MUSIC folder on your SD card.
# ICON: retrocassette
# GRID: Cassette

# Follows the launcher of muOS's own LÖVE app (2048 Plus) in muOS 2606 and 2612.
# The app's name and help text for the menu come from mux_lang.ini.

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
GAME_DIR="$APP_DIR/game"
DATA_DIR="$APP_DIR/data"

mkdir -p "$DATA_DIR"
LOG="$DATA_DIR/log.txt"
UPDATE_DIR="$DATA_DIR/update"
UPDATE_LOG="$DATA_DIR/update-log.txt" # kept across runs, unlike log.txt

# Installs the version the app downloaded and unpacked into data/update/new
# (it then quits with code 42). The old folder is kept in data/previous until
# the new version has started; data/ (settings, log) and a LÖVE runtime in
# bin/ move across. Only renames on the same card, so the swap is quick; if a
# step fails, the old folder goes back.
# A LÖVE runtime copied into bin/ by hand isn't in the package: keep it.
move_runtime() {
	if [ ! -x "$2/bin/love" ] && [ -x "$1/bin/love" ]; then
		mkdir -p "$2/bin"
		for F in "$1/bin/"*; do
			[ -e "$F" ] && [ ! -e "$2/bin/${F##*/}" ] && mv "$F" "$2/bin/"
		done
	fi
	return 0
}

apply_update() {
	NEW="$UPDATE_DIR/new/RetroCassette"
	OLD="$APP_DIR.old"
	[ -f "$NEW/mux_launch.sh" ] && [ -f "$NEW/game/main.lua" ] || return 1
	rm -rf "$OLD"
	mv "$APP_DIR" "$OLD" || return 1
	if ! mv "$OLD/data/update/new/RetroCassette" "$APP_DIR"; then
		mv "$OLD" "$APP_DIR"
		return 1
	fi
	mkdir -p "$APP_DIR/data" "$APP_DIR/bin"
	for F in "$OLD/data/"* "$OLD/data/".[!.]*; do
		[ -e "$F" ] || continue
		case "${F##*/}" in update | previous | update-trial) ;; *) mv "$F" "$APP_DIR/data/" ;; esac
	done
	move_runtime "$OLD" "$APP_DIR"
	rm -rf "$OLD/data/update" "$OLD/data/previous"
	mv "$OLD" "$APP_DIR/data/previous"
	touch "$APP_DIR/data/update-trial"
	chmod +x "$APP_DIR/mux_launch.sh"
}

# The new version quit before it got going (data/update-trial is still there):
# put the old one back, with data/.
roll_back() {
	PREV="$DATA_DIR/previous"
	BAD="$APP_DIR.bad"
	[ -f "$PREV/mux_launch.sh" ] || return 1
	rm -rf "$BAD"
	mv "$APP_DIR" "$BAD" || return 1
	if ! mv "$BAD/data/previous" "$APP_DIR"; then
		mv "$BAD" "$APP_DIR"
		return 1
	fi
	mkdir -p "$APP_DIR/data"
	for F in "$BAD/data/"* "$BAD/data/".[!.]*; do
		[ -e "$F" ] || continue
		case "${F##*/}" in update | previous | update-trial) ;; *) mv "$F" "$APP_DIR/data/" ;; esac
	done
	move_runtime "$BAD" "$APP_DIR"
	rm -rf "$BAD"
}

# muOS helpers: config access, app setup (governor, SDL, foreground process) and CAFFEINE.
# Loading a file that isn't there ends the script at once, so check each one:
# muOS drops them between versions (stage.sh is gone since 2612).
if [ -f /opt/muos/script/var/retro.sh ]; then
	for HELPER in stage retro service; do
		[ -f "/opt/muos/script/var/$HELPER.sh" ] && . "/opt/muos/script/var/$HELPER.sh"
	done
elif [ -f /opt/muos/script/var/func.sh ]; then
	. /opt/muos/script/var/func.sh
fi

# LÖVE runtime: one bundled in bin/, else the one muOS ships (shared by all
# apps since 2612, inside 2048 Plus before that), else PATH.
MUOS_SHARE="${MUOS_SHARE_DIR:-/opt/muos/share}"
LOVE=""
LOVE_LIBS=""
for DIR in "$APP_DIR/bin" "$MUOS_SHARE/runtime/love" "$MUOS_SHARE/application/2048 Plus/.game/bin"; do
	if [ -x "$DIR/love" ]; then
		LOVE="$DIR/love"
		[ -d "$DIR/libs.aarch64" ] && LOVE_LIBS="$DIR/libs.aarch64"
		break
	fi
done
if [ -z "$LOVE" ] && command -v love >/dev/null 2>&1; then
	LOVE="$(command -v love)"
fi
if [ -z "$LOVE" ]; then
	echo "LOVE runtime not found. Copy love and libs.aarch64/ into $APP_DIR/bin" >"$LOG"
	exit 1
fi

if command -v SETUP_APP >/dev/null 2>&1; then
	command -v SETUP_STAGE_OVERLAY >/dev/null 2>&1 && SETUP_STAGE_OVERLAY
	SETUP_APP "love" ""
fi

# Where to look for music: the MUSIC folder on each SD card.
if command -v GET_VAR >/dev/null 2>&1; then
	RC_SD1_MOUNT="$(GET_VAR "device" "storage/rom/mount")"
	RC_SD2_MOUNT="$(GET_VAR "device" "storage/sdcard/mount")"
	RC_MUSIC_MOUNTS="$RC_SD1_MOUNT:$RC_SD2_MOUNT"
	export RC_SD1_MOUNT RC_SD2_MOUNT RC_MUSIC_MOUNTS
	# The battery's sysfs files, for the battery icon.
	RC_BATTERY_CAPACITY="$(GET_VAR "device" "battery/capacity")"
	RC_BATTERY_CHARGER="$(GET_VAR "device" "battery/charger")"
	export RC_BATTERY_CAPACITY RC_BATTERY_CHARGER
fi

export SDL_GAMECONTROLLERCONFIG_FILE="/usr/lib/gamecontrollerdb.txt"
if [ -n "$LOVE_LIBS" ]; then
	# This LÖVE brings its own libraries. Point SDL at the Mali EGL driver, past
	# the libEGL among them, as muOS 2606 does for its own LÖVE app.
	export LD_LIBRARY_PATH="$LOVE_LIBS${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
	for MALI in /usr/lib/libmali.so /usr/lib/aarch64-linux-gnu/libmali.so; do
		if [ -e "$MALI" ]; then
			export SDL_VIDEO_EGL_DRIVER="$MALI"
			export SDL_OPENGL_ES_DRIVER=1
			break
		fi
	done
else
	# muOS's own build (2612) uses the system's libraries: put them before the
	# menu's, which the helpers above add.
	export LD_LIBRARY_PATH="/usr/lib:/usr/lib/aarch64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# Keep settings next to the app instead of in the shared home folder.
export XDG_DATA_HOME="$DATA_DIR"
export RC_FULLSCREEN=1
# For lib/update.lua: where the app lives, so it can update itself.
export RC_APP_DIR="$APP_DIR"

# Keep the device awake while the tape plays.
command -v CAFFEINE >/dev/null 2>&1 && CAFFEINE on

cd "$GAME_DIR" || exit 1
"$LOVE" "$GAME_DIR" >"$LOG" 2>&1
STATUS=$?

command -v CAFFEINE >/dev/null 2>&1 && CAFFEINE off

# 42: the app has a new version ready. Install it and start that.
if [ "$STATUS" -eq 42 ] && [ -f "$UPDATE_DIR/ready" ]; then
	rm -f "$UPDATE_DIR/ready"
	if apply_update; then
		echo "$(date): installed $(cat "$APP_DIR/version.txt" 2>/dev/null)" >>"$APP_DIR/data/update-log.txt"
		exec "$APP_DIR/mux_launch.sh"
	fi
	echo "$(date): update could not be installed; kept the old version" >>"$UPDATE_LOG"
	exec "$APP_DIR/mux_launch.sh"
fi
# A clean exit means the new version works: the old one can go (the app also
# does this itself once it has started).
if [ "$STATUS" -eq 0 ] && [ -f "$DATA_DIR/update-trial" ]; then
	rm -rf "$DATA_DIR/update-trial" "$DATA_DIR/previous"
fi
# Any other ending while the new version is still on trial: go back to the old one.
if [ -f "$DATA_DIR/update-trial" ] && [ "$STATUS" -ne 0 ]; then
	if roll_back; then
		echo "$(date): the new version did not start; went back to the old one" >>"$APP_DIR/data/update-log.txt"
		exec "$APP_DIR/mux_launch.sh"
	fi
fi
exit "$STATUS"
