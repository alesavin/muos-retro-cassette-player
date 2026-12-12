#!/bin/sh
# Tests the update swap and rollback in RetroCassette/mux_launch.sh with a fake
# LÖVE in bin/ that follows a plan, one step per run:
#   update   unpack version 0.4.0 into data/update/new and quit with 42
#   started  what lib/update.lua does once the new version is up
#   crash    quit with 1 before getting going
# Run from the repo root: sh tests/update_swap.sh
set -eu

ROOT="$(pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FAIL=0

fail() {
	echo "FAIL $1"
	FAIL=1
}

make_app() {
	DIR="$1"
	mkdir -p "$DIR/game" "$DIR/bin"
	cp "$ROOT/RetroCassette/mux_launch.sh" "$DIR/mux_launch.sh"
	chmod +x "$DIR/mux_launch.sh"
	echo "-- app" >"$DIR/game/main.lua"
	echo "$2" >"$DIR/version.txt"
}

setup() {
	rm -rf "$WORK/apps" "$WORK/log" "$WORK/plan"
	APP="$WORK/apps/RetroCassette"
	make_app "$APP" 0.3.7
	cat >"$APP/bin/love" <<'EOF'
#!/bin/sh
APP="$(cd "$(dirname "$0")/.." && pwd)"
cat "$APP/version.txt" >>"$RC_TEST_LOG"
STEP="$(head -n 1 "$RC_TEST_PLAN")"
sed -i '1d' "$RC_TEST_PLAN"
case "$STEP" in
update)
	NEW="$APP/data/update/new/RetroCassette"
	mkdir -p "$NEW/game"
	cp "$APP/mux_launch.sh" "$NEW/mux_launch.sh"
	echo "-- new" >"$NEW/game/main.lua"
	echo 0.4.0 >"$NEW/version.txt"
	echo v0.4.0 >"$APP/data/update/ready"
	exit 42
	;;
started)
	rm -rf "$APP/data/update-trial" "$APP/data/previous"
	exit 0
	;;
crash) exit 1 ;;
*) exit 0 ;;
esac
EOF
	chmod +x "$APP/bin/love"
	mkdir -p "$APP/data/love/RetroCassette"
	echo "lastDir=/mnt/mmc/MUSIC/Album" >"$APP/data/love/RetroCassette/settings.txt"
	printf '%s\n' "$@" >"$WORK/plan"
	: >"$WORK/log"
}

run() {
	RC_TEST_LOG="$WORK/log" RC_TEST_PLAN="$WORK/plan" sh "$APP/mux_launch.sh" >/dev/null 2>&1 || true
}

runs() {
	tr '\n' ' ' <"$WORK/log"
}

# Update, and the new version starts: it replaces the old one, settings kept.
setup update started
run
[ "$(runs)" = "0.3.7 0.4.0 " ] || fail "update: runs were $(runs)"
[ "$(cat "$APP/version.txt")" = 0.4.0 ] || fail "update: new version installed"
grep -q Album "$APP/data/love/RetroCassette/settings.txt" || fail "update: settings kept"
[ -x "$APP/bin/love" ] || fail "update: LÖVE runtime moved across"
[ ! -e "$APP/data/previous" ] && [ ! -e "$APP/data/update-trial" ] || fail "update: old version removed once started"
[ ! -e "$APP.old" ] && [ ! -e "$APP/data/update" ] || fail "update: nothing left behind"
[ "$(ls "$WORK/apps")" = RetroCassette ] || fail "update: one app folder"

# The new version crashes on its first start: back to the old one.
setup update crash ok
run
[ "$(runs)" = "0.3.7 0.4.0 0.3.7 " ] || fail "rollback: runs were $(runs)"
[ "$(cat "$APP/version.txt")" = 0.3.7 ] || fail "rollback: old version back"
grep -q Album "$APP/data/love/RetroCassette/settings.txt" || fail "rollback: settings kept"
[ ! -e "$APP/data/previous" ] && [ ! -e "$APP/data/update-trial" ] || fail "rollback: trial cleared"
[ "$(ls "$WORK/apps")" = RetroCassette ] || fail "rollback: one app folder"
grep -q "went back" "$APP/data/update-log.txt" || fail "rollback: logged"

# A broken unpack (no game/) is not installed.
setup update ok
sed -i 's|echo "-- new" >"$NEW/game/main.lua"|rm -rf "$NEW/game"|' "$APP/bin/love"
run
[ "$(runs)" = "0.3.7 0.3.7 " ] || fail "broken: runs were $(runs)"
[ "$(cat "$APP/version.txt")" = 0.3.7 ] || fail "broken: old version kept"

# A normal quit does nothing.
setup ok
run
[ "$(runs)" = "0.3.7 " ] || fail "plain quit: runs were $(runs)"

exit "$FAIL"
