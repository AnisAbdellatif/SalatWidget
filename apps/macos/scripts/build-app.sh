#!/usr/bin/env bash
# Builds a universal (Apple silicon + Intel) SalatWidget.app into ./build using
# SwiftPM, no Xcode project required. Run `make app` so MawaKit is built first.
#   scripts/build-app.sh            # release build
#   CONFIG=debug scripts/build-app.sh
#   ARCHS="arm64" scripts/build-app.sh   # one architecture only (faster)
#   DEV=1 scripts/build-app.sh      # "SalatWidget Dev.app": its own bundle ID, so its settings,
#                                   # Keychain token and login item stay apart from the installed app
set -euo pipefail

cd "$(dirname "$0")/.."
fallback_sdk="$(scripts/toolchain.sh)"
[[ -n "$fallback_sdk" ]] && export SDKROOT="$fallback_sdk"
CONFIG="${CONFIG:-release}"
if [[ -n "${DEV:-}" ]]; then APP="build/SalatWidget Dev.app"; else APP="build/SalatWidget.app"; fi

read -r -a ARCHS <<<"${ARCHS:-arm64 x86_64}"

binaries=()
for arch in "${ARCHS[@]}"; do
    # A scratch folder per architecture: they would otherwise share one output folder.
    options=(-c "$CONFIG" --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch")
    swift build "${options[@]}"
    binaries+=("$(swift build "${options[@]}" --show-bin-path)/SalatWidget")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/SalatWidget"
cp Support/Info.plist "$APP/Contents/Info.plist"
if [[ -n "${DEV:-}" ]]; then
    plist="$APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.anisabdellatif.SalatWidget.dev" \
        -c "Set :CFBundleName SalatWidget Dev" -c "Set :CFBundleDisplayName SalatWidget Dev" "$plist"
fi
[[ -f Support/AppIcon.icns ]] && cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature by default so Gatekeeper, the Keychain and login items accept the bundle
# locally. SIGN_IDENTITY="Developer ID Application" signs for distribution (make-dmg.sh notarizes).
identity="${SIGN_IDENTITY:--}"
if [[ "$identity" == "-" ]]; then timestamp=--timestamp=none; else timestamp=--timestamp; fi
codesign --force --options runtime "$timestamp" --sign "$identity" "$APP"

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/SalatWidget"))"
