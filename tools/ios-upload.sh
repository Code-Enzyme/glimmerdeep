#!/bin/bash
# tools/ios-upload.sh <team id> [--check] [build number]
# Builds the App Store version, signs it with the Apple Account that is signed in to Xcode, and uploads it to App Store Connect.
# With --check it stops before the upload: that proves the signing works, and registers the bundle ID the first time.
# It sends nothing to review: that is a button in App Store Connect (docs/IOS.md). Run it on a Mac, from anywhere in the repository.
set -euo pipefail
cd "$(dirname "$0")/.."

team=${1:?say which team: Xcode, Settings, Apple Accounts shows its ID, ten letters and digits}
[[ $team =~ ^[A-Z0-9]{10}$ ]] || { echo "a team ID is ten letters and digits, not \"$team\"" >&2; exit 1; }
shift
destination=upload
if [ "${1:-}" = --check ]; then destination=export; shift; fi
# every upload needs a higher number than the last; minutes since 2026 always are
build=${1:-$(( ($(date +%s) - 1767225600) / 60 ))}
[[ $build =~ ^[0-9]+$ ]] || { echo "a build number is a whole number, not \"$build\"" >&2; exit 1; }
[ -z "$(git status --porcelain -- ios)" ] || { echo "ios/ has changes that are not committed: commit them, so the upload can be made again" >&2; exit 1; }

out=$(mktemp -d "${TMPDIR:-/tmp}/glimmerdeep.XXXXXX")
trap 'rm -rf "$out"' EXIT

# The archive is not signed: signing it would need a certificate on this Mac and a registered iPhone. The export signs it, with
# the distribution certificate that Apple keeps for the team.
xcodebuild -version
xcodebuild archive -quiet -project ios/Glimmerdeep.xcodeproj -scheme Glimmerdeep -configuration Release -destination "generic/platform=iOS" \
  -archivePath "$out/Glimmerdeep.xcarchive" -derivedDataPath "$out/build" CODE_SIGNING_ALLOWED=NO \
  DEVELOPMENT_TEAM="$team" CURRENT_PROJECT_VERSION="$build"

cat > "$out/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>$destination</string>
	<key>teamID</key>
	<string>$team</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>uploadSymbols</key>
	<true/>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$out/Glimmerdeep.xcarchive" -exportOptionsPlist "$out/options.plist" -exportPath "$out/export" -allowProvisioningUpdates

if [ $destination = export ]; then
  unzip -q "$out/export/Glimmerdeep.ipa" -d "$out/ipa"
  codesign --verify --strict "$out/ipa/Payload/Glimmerdeep.app"
  codesign -dvv "$out/ipa/Payload/Glimmerdeep.app" 2>&1 | grep -E "^(Identifier|Authority|TeamIdentifier)"
  echo "build $build is signed and ready. Nothing was uploaded."
else
  echo "uploaded build $build. App Store Connect shows it under TestFlight in a few minutes."
fi
