#!/usr/bin/env bash
# Gets the signing profile that lets the Mac app use iCloud, once per developer
# account: scripts/TalCual.provisionprofile (not in git). package-app.sh puts it
# in the app when it's there; without it Tal Cual works, but can't sync notes.
#
# Apple only hands these out for an Xcode app, so this makes an empty one with
# Tal Cual's app ID and keeps its profile. It needs XcodeGen, an Apple account in
# Xcode > Settings > Accounts, and a paid team.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEAM="${TALCUAL_TEAM_ID:-NMS9BRYX9R}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/talcual-profile.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"
mkdir src
echo 'import SwiftUI
@main struct Empty: App { var body: some Scene { WindowGroup { Text("") } } }' > src/App.swift
cat > project.yml <<YML
name: Empty
targets:
  Empty:
    type: application
    platform: macOS
    deploymentTarget: "15.0"
    sources: [src]
    settings:
      base: { DEVELOPMENT_TEAM: $TEAM, CODE_SIGN_STYLE: Automatic, SWIFT_VERSION: "5.0", ENABLE_HARDENED_RUNTIME: YES,
              PRODUCT_BUNDLE_IDENTIFIER: com.amongthestones.vocal, GENERATE_INFOPLIST_FILE: YES }
    entitlements:
      path: Empty.entitlements
      properties:
        com.apple.developer.icloud-container-identifiers: [iCloud.com.amongthestones.recado]
        com.apple.developer.ubiquity-container-identifiers: [iCloud.com.amongthestones.recado]
        com.apple.developer.icloud-services: [CloudDocuments]
        com.apple.developer.icloud-container-environment: Production
schemes: { Empty: { build: { targets: { Empty: all } } } }
YML
cat > export.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>method</key><string>developer-id</string><key>teamID</key><string>$TEAM</string><key>signingStyle</key><string>automatic</string><key>iCloudContainerEnvironment</key><string>Production</string></dict></plist>
PLIST
xcodegen -q
run() { "$@" > log.txt 2>&1 || { grep "error:" log.txt | sort -u >&2; exit 1; }; }
run xcodebuild -scheme Empty -destination "generic/platform=macOS" -archivePath a.xcarchive -derivedDataPath dd \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration archive
run xcodebuild -exportArchive -archivePath a.xcarchive -exportPath out -exportOptionsPlist export.plist -allowProvisioningUpdates
cp out/Empty.app/Contents/embedded.provisionprofile "$ROOT/scripts/TalCual.provisionprofile"
echo "Saved: scripts/TalCual.provisionprofile"
