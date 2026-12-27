#!/usr/bin/env bash
# Builds Tal Cual.app and installs it to /Applications. Re-run after code changes.
# Same approach as Faro's and Canteiro's package scripts.
#
# It's signed with your Developer ID when the keychain has one (an Apple
# Development certificate otherwise), so macOS sees each build as the same app
# and keeps the microphone, Input Monitoring and Accessibility permissions.
# With neither it signs ad hoc, and the permissions reset on every build.
#
# --release also puts the speech model inside the app, has Apple notarize it,
# and leaves dist/TalCual-<version>.zip for GitHub Releases. It needs a
# "Developer ID Application" certificate and notarytool credentials saved once:
#   xcrun notarytool store-credentials talcual-notary --apple-id <email> --team-id <team>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Tal Cual"
# The program inside, and the zip.
PRODUCT="TalCual"
# Kept from when the app was called Vocal, so macOS keeps its permissions.
BUNDLE_ID="com.amongthestones.vocal"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
INSTALL_DIR="${TALCUAL_INSTALL_DIR:-/Applications}"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
SOURCE_ICON="$ROOT/Resources/AppIcon.png"
ENTITLEMENTS="$ROOT/scripts/TalCual.entitlements"
# From make-icloud-profile.sh. Optional: only syncing notes needs it.
PROFILE="$ROOT/scripts/TalCual.provisionprofile"
MODEL="$HOME/Library/Application Support/Tal Cual/Models/parakeet-ultra"
INSTALL=1
RELEASE=0
SIGN_ID="${TALCUAL_SIGN_ID:-}"
NOTARY_PROFILE="${TALCUAL_NOTARY_PROFILE:-talcual-notary}"

VERSION="$(git -C "$ROOT" describe --tags --match 'v*' --abbrev=0 2>/dev/null | sed 's/^v//' || true)"
VERSION="${TALCUAL_VERSION:-${VERSION:-0.1.0}}"
BUILD_NUMBER="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)"

for arg in "$@"; do
  case "$arg" in
    --no-install) INSTALL=0 ;;
    --release) RELEASE=1; INSTALL=0 ;;
    -h|--help)
      echo "Usage: $0 [--no-install] [--release]"
      echo "  Builds dist/Tal Cual.app and copies it to $INSTALL_DIR"
      echo "  --release: model inside, Developer ID, notarized, dist/TalCual-<version>.zip; doesn't install."
      echo "  TALCUAL_SIGN_ID and TALCUAL_NOTARY_PROFILE pick the certificate and credentials."
      exit 0
      ;;
    *)
      echo "Unknown option: $arg (try --help)" >&2
      exit 1
      ;;
  esac
done

# Converts the square PNG master into AppIcon.icns.
build_icns() {
  local src="$1" dest="$2" work iconset size
  work="$(mktemp -d "${TMPDIR:-/tmp}/talcual-icon.XXXXXX")"
  iconset="$work/AppIcon.iconset"
  mkdir -p "$iconset"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$src" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$src" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$iconset" -o "$dest"
  rm -rf "$work"
}

cd "$ROOT"
swift build -c release --product "$PRODUCT"
BINARY="$(swift build -c release --show-bin-path)/$PRODUCT"

rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"
cp "$BINARY" "$MACOS/$PRODUCT"

# Stamp the SDK it was built with, so macOS doesn't run it in compatibility mode.
SDK_VERSION="$(xcrun --show-sdk-version)"
MIN_VERSION="$(sed -n 's/.*\.macOS(\.v\([0-9]*\)).*/\1/p' "$ROOT/Package.swift").0"
xcrun vtool -set-build-version macos "$MIN_VERSION" "$SDK_VERSION" -replace \
  -output "$MACOS/$PRODUCT" "$MACOS/$PRODUCT"
chmod +x "$MACOS/$PRODUCT"

# Resources/AppIcon.icon holds the light and dark icons; compiling it needs
# Xcode. With only the command line tools, the light one from the PNG is used.
ICON_NAME_KEY=""
if xcrun --find actool >/dev/null 2>&1; then
  xcrun actool "$ROOT/Resources/AppIcon.icon" --compile "$RESOURCES" --app-icon AppIcon --platform macosx \
    --minimum-deployment-target "$MIN_VERSION" --target-device mac --output-partial-info-plist "$DIST/icon.plist" >/dev/null
  rm -f "$DIST/icon.plist"
  ICON_NAME_KEY="<key>CFBundleIconName</key><string>AppIcon</string>"
elif [[ -f "$SOURCE_ICON" ]]; then
  build_icns "$SOURCE_ICON" "$RESOURCES/AppIcon.icns"
else
  echo "warning: no Resources/AppIcon.png" >&2
fi

if [[ "$RELEASE" -eq 1 ]]; then
  # A downloaded copy has no install script, so the model travels inside the
  # app and Tal Cual never needs the network.
  if [[ ! -d "$MODEL/Encoder.mlmodelc" ]]; then
    "$ROOT/scripts/install-model.sh"
  fi
  mkdir -p "$RESOURCES/Models"
  cp -R "$MODEL" "$RESOURCES/Models/parakeet-ultra"
fi

cat > "$CONTENTS/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>${PRODUCT}</string>
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleDisplayName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_NUMBER}</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	${ICON_NAME_KEY}
	<key>LSMinimumSystemVersion</key>
	<string>${MIN_VERSION}</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSUbiquitousContainers</key>
	<dict>
		<key>iCloud.com.amongthestones.recado</key>
		<dict>
			<key>NSUbiquitousContainerIsDocumentScopePublic</key>
			<true/>
			<key>NSUbiquitousContainerName</key>
			<string>Tal Cual</string>
			<key>NSUbiquitousContainerSupportedFolderLevels</key>
			<string>Any</string>
		</dict>
	</dict>
	<key>NSMicrophoneUsageDescription</key>
	<string>Tal Cual records your voice while you hold the dictation key and turns it into text on this Mac. Nothing is sent anywhere.</string>
</dict>
</plist>
EOF

if [[ -z "$SIGN_ID" ]]; then
  SIGN_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi

# iCloud needs Apple's profile inside the app. macOS won't open an app that asks
# for iCloud without one, or with one from another team, so then it's left out.
if [[ -f "$PROFILE" ]]; then
  security cms -D -i "$PROFILE" > "$DIST/profile.plist" 2>/dev/null
  TEAM="$(plutil -extract TeamIdentifier.0 raw "$DIST/profile.plist")"
  rm -f "$DIST/profile.plist"
  if [[ "$SIGN_ID" == "Developer ID Application:"*"($TEAM)" ]]; then
    cp "$PROFILE" "$CONTENTS/embedded.provisionprofile"
    cp "$ENTITLEMENTS" "$DIST/icloud.entitlements"
    ENTITLEMENTS="$DIST/icloud.entitlements"
    add() { /usr/libexec/PlistBuddy -c "Add :$1 $2" "$ENTITLEMENTS"; }
    add com.apple.application-identifier "string $TEAM.$BUNDLE_ID"
    add com.apple.developer.team-identifier "string $TEAM"
    add com.apple.developer.icloud-container-environment "string Production"
    for list in icloud-container-identifiers:iCloud.com.amongthestones.recado \
                ubiquity-container-identifiers:iCloud.com.amongthestones.recado icloud-services:CloudDocuments; do
      add "com.apple.developer.${list%%:*}" array
      add "com.apple.developer.${list%%:*}:0" "string ${list#*:}"
    done
    echo "iCloud: on"
  fi
fi

if [[ "$RELEASE" -eq 1 ]]; then
  if [[ -z "$SIGN_ID" ]]; then
    echo "error: no Developer ID Application certificate in the keychain" >&2
    exit 1
  fi
  # The hardened runtime, which notarizing requires. It blocks the microphone
  # unless the entitlement asks for it.
  codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" "$APP"
  codesign --verify --strict --verbose=1 "$APP"
  echo "Signed: $APP with $SIGN_ID"

  ZIP="$DIST/$PRODUCT-$VERSION.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Notarizing (this usually takes a few minutes)…"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  # Attach Apple's ticket to the app so it opens offline too, then zip the
  # stapled app for release.
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  spctl --assess --type execute --verbose=2 "$APP"
  echo "Ready: $ZIP (version $VERSION, build $BUILD_NUMBER, $(du -h "$ZIP" | cut -f1))"
  exit 0
fi

if [[ -z "$SIGN_ID" ]]; then
  SIGN_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)"
fi
if [[ -n "$SIGN_ID" ]]; then
  # The same signature as a release, without the timestamp server, so it
  # works offline. Not notarized, which only matters on other Macs.
  codesign --force --options runtime --timestamp=none --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" "$APP"
  echo "Signed with: $SIGN_ID"
else
  codesign --force --sign - --timestamp=none "$APP"
  echo "warning: ad-hoc signed; permissions will reset after each rebuild" >&2
fi

echo "Built: $APP (version $VERSION, build $BUILD_NUMBER)"

if [[ "$INSTALL" -eq 1 ]]; then
  # It was called Vocal, then Recado. All have the same app ID, so only one can stay.
  for name in "$PRODUCT" Recado Vocal; do
    if pgrep -xq "$name"; then
      echo "Quitting running ${name}…"
      pkill -x "$name" || true
      sleep 0.5
    fi
  done
  for name in Recado Vocal; do
    OLD="$INSTALL_DIR/$name.app"
    if [[ "$(defaults read "$OLD/Contents/Info" CFBundleIdentifier 2>/dev/null)" == "$BUNDLE_ID" ]]; then
      rm -rf "$OLD"
      echo "Removed: $OLD"
    fi
  done
  mkdir -p "$INSTALL_DIR"
  rm -rf "$INSTALL_DIR/$APP_NAME.app"
  cp -R "$APP" "$INSTALL_DIR/"
  # Nudge Finder and Spotlight to pick up the icon.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$INSTALL_DIR/$APP_NAME.app" 2>/dev/null || true
  echo "Installed: $INSTALL_DIR/$APP_NAME.app"
fi
