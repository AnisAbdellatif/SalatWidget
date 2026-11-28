#!/usr/bin/env bash
# Packages build/SalatWidget.app (from `make app`) into build/SalatWidget-<version>.dmg,
# a drag-to-Applications disk image, and prints its SHA-256 for the Homebrew cask.
set -euo pipefail

cd "$(dirname "$0")/.."
APP="build/SalatWidget.app"
[[ -d "$APP" ]] || { echo "Missing $APP: run 'make app' first." >&2; exit 1; }

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
dmg="build/SalatWidget-$version.dmg"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp -R "$APP" "$stage/"
ln -s /Applications "$stage/Applications"

rm -f "$dmg"
hdiutil create -quiet -volname "SalatWidget" -srcfolder "$stage" -format UDZO -ov "$dmg"

# Developer ID build: sign the image, notarize it (App Store Connect API key in ASC_KEY_PATH,
# ASC_KEY_ID, ASC_ISSUER_ID in CI, or a keychain profile made once with
# `xcrun notarytool store-credentials <name>` and passed as NOTARY_PROFILE), staple the ticket.
if [[ -n "${SIGN_IDENTITY:-}" && "$SIGN_IDENTITY" != "-" ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"
    notary=()
    if [[ -n "${ASC_KEY_PATH:-}" ]]; then
        notary=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
    elif [[ -n "${NOTARY_PROFILE:-}" ]]; then
        notary=(--keychain-profile "$NOTARY_PROFILE")
    fi
    if (( ${#notary[@]} )); then
        xcrun notarytool submit "$dmg" "${notary[@]}" --wait
        xcrun stapler staple "$dmg"
    else
        echo "Signed but not notarized: set ASC_KEY_PATH or NOTARY_PROFILE." >&2
    fi
fi

echo "Built $dmg"
shasum -a 256 "$dmg"
