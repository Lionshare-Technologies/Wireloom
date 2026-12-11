#!/bin/bash
#
# wireloom-verify.sh — run the same checks as .github/workflows/ci.yml on a
# local Mac and write a short report (verify-report.txt) to paste back.
#
# Usage: buildscripts/wireloom-verify.sh [lint] [mac] [ios]
#   With no arguments, runs all three stages.
#
# Environment:
#   IOS_DESTINATION  xcodebuild destination for the iOS stage
#                    (default: "platform=iOS Simulator,name=iPhone 17")
#   MAC_DESTINATION  (default: "platform=macOS,arch=$(uname -m)")

set -uo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

out_dir="$repo_root/.verify"
report="$repo_root/verify-report.txt"
mkdir -p "$out_dir"

derived_data="$HOME/Library/Caches/wireloom-verify/DerivedData"
# An earlier version of this script built inside the repository. Remove that copy.
rm -rf "$out_dir/DerivedData"

ios_destination="${IOS_DESTINATION:-platform=iOS Simulator,name=iPhone 17}"
mac_destination="${MAC_DESTINATION:-platform=macOS,arch=$(uname -m)}"

stages=("$@")
if [[ ${#stages[@]} -eq 0 ]]; then
	stages=(lint mac ios)
fi

overall=0

{
	echo "Wireloom verify report"
	echo "date:   $(date -u +%Y-%m-%dT%H:%M:%SZ)"
	echo "branch: $(git rev-parse --abbrev-ref HEAD)"
	echo "commit: $(git rev-parse --short HEAD)"
	echo "dirty:  $(git status --porcelain | wc -l | tr -d ' ') changed files"
	echo "xcode:  $(xcodebuild -version 2>/dev/null | tr '\n' ' ')"
	echo "lint:   swiftlint $(swiftlint version 2>/dev/null || echo 'not installed') ($(command -v swiftlint || echo '-'))"
	echo "stages: ${stages[*]}"
} > "$report"

section() {
	printf '\n===== %s =====\n' "$1" >> "$report"
}

# Append the interesting lines of an xcodebuild log to the report.
summarize_build_log() {
	local log="$1"
	local errors warnings failures

	errors=$(grep -E "(: error: |^error: |^xcodebuild: error)" "$log" | sort -u | head -150)
	warnings=$(grep -E "^[^[:space:]].*:[0-9]+:[0-9]+: warning:" "$log" \
		| grep -v "SourcePackages/checkouts" \
		| grep -v "/DerivedData/" \
		| sort -u | head -100)
	failures=$(grep -E "(Test Case .* failed|: error: -\[|✘|Testing failed|\*\* (BUILD|TEST) FAILED \*\*)" "$log" | sort -u | head -100)

	if [[ -n "$errors" ]]; then
		printf -- '--- errors (max 150) ---\n%s\n' "$errors" >> "$report"
	fi
	if [[ -n "$warnings" ]]; then
		printf -- '--- first-party warnings, these fail CI (max 100) ---\n%s\n' "$warnings" >> "$report"
	fi
	if [[ -n "$failures" ]]; then
		printf -- '--- test failures (max 100) ---\n%s\n' "$failures" >> "$report"
	fi
	printf -- '--- last lines of log ---\n' >> "$report"
	tail -n 15 "$log" >> "$report"
}

run_xcodebuild_stage() {
	local name="$1"; shift
	local log="$out_dir/$name.log"
	local bundle="$out_dir/$name.xcresult"
	rm -rf "$bundle"

	section "$name"
	echo "Running $name tests (full log: .verify/$name.log) ..."
	# Build into the script's own DerivedData. These builds are unsigned, and sharing
	# Xcode's default DerivedData leaves an unsigned test bundle inside the app, which
	# then makes a signed Run from Xcode fail at CodeSign. It lives outside the
	# repository so SwiftLint does not lint the package checkouts inside it.
	xcodebuild "$@" -derivedDataPath "$derived_data" -resultBundlePath "$bundle" test > "$log" 2>&1
	local status=$?

	local warning_status=0
	./buildscripts/fail_on_warnings.sh "$log" > /dev/null 2>&1 || warning_status=$?

	if [[ $status -eq 0 && $warning_status -eq 0 ]]; then
		echo "RESULT: PASS" >> "$report"
		grep -E "(Executed [0-9]+ tests|Test run with [0-9]+ tests)" "$log" | tail -n 3 >> "$report"
	else
		echo "RESULT: FAIL (xcodebuild exit $status, warnings check exit $warning_status)" >> "$report"
		summarize_build_log "$log"
		overall=1
	fi
}

for stage in "${stages[@]}"; do
	case "$stage" in
	lint)
		section "lint"
		if ! command -v swiftlint > /dev/null; then
			echo "RESULT: SKIPPED (swiftlint not installed; brew install swiftlint)" >> "$report"
			overall=1
			continue
		fi
		echo "Running SwiftLint ..."
		if swiftlint lint --strict --quiet > "$out_dir/lint.log" 2>&1; then
			echo "RESULT: PASS" >> "$report"
		elif grep -q "is not a valid rule identifier" "$out_dir/lint.log"; then
			# An old SwiftLint does not know rules named in .swiftlint.yml and
			# prints its whole rule list; that is a tooling problem, not a lint result.
			echo "RESULT: SKIPPED (swiftlint $(swiftlint version) is too old for .swiftlint.yml)" >> "$report"
			grep "is not a valid rule identifier" "$out_dir/lint.log" | sort -u >> "$report"
			overall=1
		else
			echo "RESULT: FAIL" >> "$report"
			head -n 150 "$out_dir/lint.log" >> "$report"
			overall=1
		fi
		;;
	mac)
		PROJECT_DIR="$repo_root" ./buildscripts/updateSecrets.sh > "$out_dir/secrets.log" 2>&1
		run_xcodebuild_stage mac \
			-project NetNewsWire.xcodeproj \
			-scheme NetNewsWire \
			-testPlan NetNewsWire-CI \
			-xcconfig .github/macos-ci-no-signing.xcconfig \
			-destination "$mac_destination"
		;;
	ios)
		PROJECT_DIR="$repo_root" ./buildscripts/updateSecrets.sh > "$out_dir/secrets.log" 2>&1
		run_xcodebuild_stage ios \
			-project NetNewsWire.xcodeproj \
			-scheme NetNewsWire-iOS \
			-testPlan NetNewsWire-iOS \
			-xcconfig .github/ios-ci-no-signing.xcconfig \
			-destination "$ios_destination" \
			'OTHER_SWIFT_FLAGS=$(inherited) -DDEBUG -DSKIP_APP_GROUP_ACCESS'
		;;
	*)
		echo "Unknown stage: $stage (expected lint, mac or ios)" >&2
		exit 2
		;;
	esac
done

section "overall"
if [[ $overall -eq 0 ]]; then
	echo "PASS" >> "$report"
else
	echo "FAIL" >> "$report"
fi

echo ""
echo "Report written to verify-report.txt:"
echo ""
cat "$report"
exit $overall
