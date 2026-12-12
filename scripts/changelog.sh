#!/bin/sh
# Prints the bullets under "## <version>" in CHANGELOG.md, for the release notes.
# Fails when that section is missing or empty, so a release can't go out without one.
# Usage: scripts/changelog.sh <version>
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:?usage: scripts/changelog.sh <version>}"

notes="$(awk -v v="$VERSION" '
	/^## / { if (found) exit; found = ($2 == v); next }
	found && NF { print }
' "$ROOT/CHANGELOG.md")"

if [ -z "$notes" ]; then
	echo "CHANGELOG.md has no \"## $VERSION\" section with bullets" >&2
	exit 1
fi
printf '%s\n' "$notes"
