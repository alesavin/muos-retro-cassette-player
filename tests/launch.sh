#!/bin/sh
# Tests that RetroCassette/mux_launch.sh starts LÖVE on the muOS versions it
# supports, with a stand-in for /opt/muos laid out like each of them.
# Run from the repo root: sh tests/launch.sh
set -eu

ROOT="$(pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FAIL=0

fail() {
	echo "FAIL $1"
	FAIL=1
}

# A LÖVE that notes which one it is and what it was given.
fake_love() {
	mkdir -p "$1"
	cat >"$1/love" <<'LOVE'
#!/bin/sh
{
	echo "love=$0"
	echo "libs=$LD_LIBRARY_PATH"
	echo "sd1=${RC_SD1_MOUNT-}"
	echo "setup=${TEST_SETUP-}"
	echo "stage=${TEST_STAGE-}"
} >"$TEST_OUT"
LOVE
	chmod +x "$1/love"
}

setup() {
	rm -rf "$WORK/muos" "$WORK/app" "$WORK/out"
	MUOS="$WORK/muos"
	APP="$WORK/app/RetroCassette"
	mkdir -p "$MUOS/script/var" "$APP/game"
	sed "s|/opt/muos|$MUOS|g" "$ROOT/RetroCassette/mux_launch.sh" >"$APP/mux_launch.sh"
	cat >"$MUOS/script/var/retro.sh" <<'HELPERS'
export LD_LIBRARY_PATH=/menu/lib
GET_VAR() { echo "/$2"; }
SETUP_APP() { export TEST_SETUP="$1"; }
HELPERS
	echo 'CAFFEINE() { :; }' >"$MUOS/script/var/service.sh"
}

run() {
	env -u LD_LIBRARY_PATH -u MUOS_SHARE_DIR TEST_OUT="$WORK/out" sh "$APP/mux_launch.sh" >/dev/null 2>&1 || true
	[ -f "$WORK/out" ] || echo "love did not run" >"$WORK/out"
}

has() {
	grep -qxF "$2" "$WORK/out" || fail "$1: no \"$2\" in: $(tr '\n' ' ' <"$WORK/out")"
}

# 2606: stage.sh is there, LÖVE and its libraries are inside 2048 Plus.
setup
echo 'SETUP_STAGE_OVERLAY() { export TEST_STAGE=on; }' >"$MUOS/script/var/stage.sh"
BIN="$MUOS/share/application/2048 Plus/.game/bin"
fake_love "$BIN"
mkdir -p "$BIN/libs.aarch64"
run
has 2606 "love=$BIN/love"
has 2606 "libs=$BIN/libs.aarch64:/menu/lib"
has 2606 "sd1=/storage/rom/mount"
has 2606 "setup=love"
has 2606 "stage=on"

# 2612: no stage.sh, 2048 Plus has no LÖVE; one shared LÖVE on the system's libraries.
setup
mkdir -p "$MUOS/share/application/2048 Plus/.game"
fake_love "$WORK/muos/usr/bin"
mkdir -p "$MUOS/share/runtime/love"
ln -s "$WORK/muos/usr/bin/love" "$MUOS/share/runtime/love/love"
run
has 2612 "love=$MUOS/share/runtime/love/love"
has 2612 "libs=/usr/lib:/usr/lib/aarch64-linux-gnu:/menu/lib"
has 2612 "sd1=/storage/rom/mount"
has 2612 "setup=love"

# A LÖVE copied into bin/ comes before muOS's.
fake_love "$APP/bin"
mkdir -p "$APP/bin/libs.aarch64"
run
has bundled "love=$APP/bin/love"
has bundled "libs=$APP/bin/libs.aarch64:/menu/lib"

exit "$FAIL"
