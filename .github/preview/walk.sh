#!/bin/bash
# Temporary: runs walks from WalkTests.swift on a simulator.
#   walk.sh <simulator udid> <folder for screenshots> <test>...
# It changes the checkout it runs in, so run it in a throwaway one: the UI test
# target is still set up for iOS and no scheme runs it, and the app gets sample
# search results so that a walk does not depend on the search services.
set -uo pipefail
cd "$(dirname "$0")/../.."
udid=$1 shots=$2; shift 2

schemes=TheArchive/TheArchive.xcodeproj/xcshareddata/xcschemes
sed -e 's/297D62842F71F9060021A50A/297D628E2F71F9060021A50A/' \
    -e 's/TheArchiveTests/TheArchiveUITests/g' \
    "$schemes/TheArchive.xcscheme" > "$schemes/Preview.xcscheme"
cp .github/preview/WalkTests.swift TheArchive/TheArchiveUITests/
# The app as it was on master has no place for sample results.
if [ -z "${WITHOUT_SAMPLES:-}" ]; then
  cp .github/preview/SampleSearch.swift TheArchive/TheArchive/Services/
  sed -i '' 's/SearchViewModel(services: .live)/SearchViewModel(services: .preview)/' \
      TheArchive/TheArchive/TheArchiveApp.swift
fi

only=()
for t in "$@"; do only+=("-only-testing:TheArchiveUITests/WalkTests/$t"); done
export TEST_RUNNER_SHOT_DIR=$shots
xcodebuild test -project TheArchive/TheArchive.xcodeproj -scheme Preview \
  -destination "id=$udid" -derivedDataPath dd -parallel-testing-enabled NO "${only[@]}" \
  SUPPORTED_PLATFORMS="appletvos appletvsimulator" TARGETED_DEVICE_FAMILY=3 \
  TVOS_DEPLOYMENT_TARGET=17.0 > walk.log 2>&1
result=$?
grep -E "error:|TRACE|Test Case .* (passed|failed)|Executed|\*\* " walk.log
exit $result
