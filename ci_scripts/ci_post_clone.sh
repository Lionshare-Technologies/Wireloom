#!/bin/sh

# Xcode Cloud runs this after it clones the repository.
#
# Wireloom keeps its signing settings outside the repository, in
# ../SharedXcodeSettings/DeveloperSettings.xcconfig (see
# xcconfig/common/NetNewsWire_codesigning_common.xcconfig). An Xcode Cloud
# clone has no such folder, so this script writes the file from an
# environment variable defined in the workflow:
#
#   WIRELOOM_DEVELOPMENT_TEAM   the Apple Developer Team ID (mark it Secret)
#
# The Team ID is never printed and never stored in the repository.

set -eu

repository="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "$0")/.." && pwd)}"
settings_directory="$repository/../SharedXcodeSettings"
settings_file="$settings_directory/DeveloperSettings.xcconfig"

if [ -z "${WIRELOOM_DEVELOPMENT_TEAM:-}" ]; then
	echo "ci_post_clone: WIRELOOM_DEVELOPMENT_TEAM is not set; DeveloperSettings.xcconfig was not written."
	echo "ci_post_clone: define it in the workflow's environment variables if signing fails."
	exit 0
fi

mkdir -p "$settings_directory"
{
	echo "// Written by ci_scripts/ci_post_clone.sh for an Xcode Cloud build."
	echo "DEVELOPMENT_TEAM = $WIRELOOM_DEVELOPMENT_TEAM"
	echo "CODE_SIGN_STYLE = Automatic"
} > "$settings_file"

echo "ci_post_clone: wrote DeveloperSettings.xcconfig."
