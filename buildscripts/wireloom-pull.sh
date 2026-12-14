#!/bin/bash
#
# wireloom-pull.sh: update the Wireloom checkout from GitHub.
#
# Use this instead of `git pull`. Xcode rewrites some tracked files on every
# build: the string catalogs (*.xcstrings), which it syncs with the text in
# the code, and Info.plist files, which it re-saves with sorted keys. Those
# changes are Xcode's own output, and they make `git pull` refuse to run.
#
# This script discards local changes to those files only, then pulls.
# If any other file has local changes, it stops without touching anything
# and lists them, so real work is never thrown away.

set -euo pipefail

cd "$(dirname "$0")/.."

is_xcode_output() {
	case "$1" in
		*.xcstrings|*Info.plist) return 0 ;;
		*) return 1 ;;
	esac
}

xcode_output=()
other_changes=()
while IFS= read -r path; do
	[[ -z "$path" ]] && continue
	if is_xcode_output "$path"; then
		xcode_output+=("$path")
	else
		other_changes+=("$path")
	fi
done < <(git diff --name-only HEAD)

if [[ ${#other_changes[@]} -gt 0 ]]; then
	echo "Not pulling: these files have local changes that are not Xcode's output:"
	printf '  %s\n' "${other_changes[@]}"
	echo "Commit them, or discard them with: git checkout -- <file>"
	exit 1
fi

if [[ ${#xcode_output[@]} -gt 0 ]]; then
	echo "Discarding Xcode's changes to:"
	printf '  %s\n' "${xcode_output[@]}"
	git checkout -- "${xcode_output[@]}"
fi

git pull --ff-only
git log -1 --oneline
