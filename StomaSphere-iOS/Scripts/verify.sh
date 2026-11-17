#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-unit}"
destination="${DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5}"
artifacts="${QA_ARTIFACTS:-$PWD/build/ReleaseQA}"
mkdir -p "$artifacts"
xcodebuild -version
python3 Scripts/generate_project.py
common=(-project StomaSphere.xcodeproj -scheme StomaSphere -destination "$destination" -derivedDataPath "$artifacts/DerivedData" CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 180)
case "$mode" in
  unit) xcodebuild "${common[@]}" -only-testing:StomaSphereTests -resultBundlePath "$artifacts/Unit.xcresult" test ;;
  ui) xcodebuild "${common[@]}" -only-testing:StomaSphereUITests -skip-testing:StomaSphereUITests/ReleaseScopeUITests -resultBundlePath "$artifacts/UI.xcresult" test ;;
  release)
    xcodebuild "${common[@]}" -configuration Release ENABLE_TESTABILITY=YES \
      -only-testing:StomaSphereTests/ReleaseReadinessTests \
      -only-testing:StomaSphereTests/CareCalendarTests \
      -only-testing:StomaSphereTests/MealTests \
      -only-testing:StomaSphereUITests/ReleaseScopeUITests \
      -only-testing:StomaSphereUITests/ReleaseFunctionUITests \
      -only-testing:StomaSphereUITests/CareCalendarUITests \
      -only-testing:StomaSphereUITests/MealPhotoUITests \
      -only-testing:StomaSphereUITests/StomaSphereUITests/testWholeFoodsBrowseLogAndSearch \
      -resultBundlePath "$artifacts/Release.xcresult" test
    ;;
  archive) xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere -configuration Release -destination 'generic/platform=iOS' -archivePath "$artifacts/StomaSphere.xcarchive" CODE_SIGNING_ALLOWED=NO archive ;;
  *) echo 'Usage: Scripts/verify.sh unit|ui|release|archive' >&2; exit 2 ;;
esac
