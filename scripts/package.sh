#!/bin/bash
# Builds the screen saver and the preview app and packs them into a disk image, ready to
# hand to someone else.
#
#   scripts/package.sh 1.2.0
#
# What it does beyond building depends on the environment:
#
#   SIGNING_IDENTITY   A "Developer ID Application" identity (its name or hash) in a keychain
#                      that is unlocked. With it, both bundles and the disk image are signed
#                      with the hardened runtime and a secure timestamp. Without it they are
#                      signed ad hoc, which only suits the Mac that built them.
#   NOTARY_KEY, NOTARY_KEY_ID, NOTARY_ISSUER_ID
#                      An App Store Connect API key (the path to its .p8 file, its key ID and
#                      its issuer ID). With these the disk image is notarized by Apple and
#                      the ticket stapled to it. Needs SIGNING_IDENTITY.
#   BUILD_NUMBER       The build number to stamp (default 1).
#
# The result is build/release/DigitalRain-<version>.dmg and a .sha256 beside it.

set -euo pipefail

version=${1:?usage: scripts/package.sh <version>}
if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
	echo "The version must look like 1.2.0, not '$version'" >&2
	exit 1
fi

cd "$(dirname "$0")/.."
products=build/Build/Products/Release
saver="$products/Digital Rain.saver"
app="$products/Digital Rain Preview.app"
out=build/release
stage=$out/stage
dmg=$out/DigitalRain-$version.dmg

echo "==> Building $version"
for scheme in DigitalRain DigitalRainPreview; do
	xcodebuild -project DigitalRainSaver.xcodeproj -derivedDataPath build -quiet \
		-scheme "$scheme" -configuration Release build \
		MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-1}" \
		ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO
done
# A release is for Apple silicon and Intel Macs alike
for binary in "$saver/Contents/MacOS/Digital Rain" "$app/Contents/MacOS/Digital Rain Preview"; do
	if [[ $(lipo -archs "$binary") != "x86_64 arm64" ]]; then
		echo "Expected a universal binary, but $binary has: $(lipo -archs "$binary")" >&2
		exit 1
	fi
done

identity=${SIGNING_IDENTITY:-}
if [[ -n $identity ]]; then
	echo "==> Signing with $identity"
	sign=(codesign --force --sign "$identity" --options runtime --timestamp)
else
	echo "==> Signing ad hoc (set SIGNING_IDENTITY for a build other Macs will open)"
	sign=(codesign --force --sign - --options runtime)
fi
# Neither bundle contains other code, so there is nothing to sign inside them first
"${sign[@]}" "$saver"
"${sign[@]}" --entitlements Sources/Preview/Preview.entitlements "$app"
codesign --verify --strict --verbose=2 "$saver" "$app"

echo "==> Making the disk image"
rm -rf "$out"
mkdir -p "$stage"
ditto "$saver" "$stage/Digital Rain.saver"
ditto "$app" "$stage/Digital Rain Preview.app"
cp LICENSE "$stage/LICENSE.txt"
cat > "$stage/Read Me.txt" <<TEXT
Digital Rain $version

Digital Rain.saver
    The screen saver. Double-click it and macOS offers to install it; then choose
    Digital Rain in System Settings > Screen Saver.

Digital Rain Preview.app
    The same rain in a window beside its settings. Drag it to Applications, or run it
    from here.

This is an AI-generated Metal conversion of Rezmason's "matrix":
https://github.com/Rezmason/matrix

https://github.com/jamieshorten/DigitalRainSaver
TEXT
hdiutil create -quiet -volname "Digital Rain $version" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg"
rm -rf "$stage"

if [[ -n $identity ]]; then
	codesign --force --sign "$identity" --timestamp "$dmg"
fi

if [[ -n ${NOTARY_KEY:-} ]]; then
	if [[ -z $identity ]]; then
		echo "Notarizing needs SIGNING_IDENTITY: Apple only notarizes Developer ID signed code" >&2
		exit 1
	fi
	echo "==> Notarizing (this usually takes a few minutes)"
	credentials=(--key "$NOTARY_KEY" --key-id "${NOTARY_KEY_ID:?}" --issuer "${NOTARY_ISSUER_ID:?}")
	result=$(xcrun notarytool submit "$dmg" "${credentials[@]}" --wait --output-format json)
	echo "$result"
	id=$(/usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])' <<<"$result")
	status=$(/usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["status"])' <<<"$result")
	# Apple's log says what it objected to, and lists warnings even when it accepts
	xcrun notarytool log "$id" "${credentials[@]}" || true
	if [[ $status != Accepted ]]; then
		echo "Apple did not accept the disk image: $status" >&2
		exit 1
	fi
	xcrun stapler staple "$dmg"
	xcrun stapler validate "$dmg"
else
	echo "==> Not notarized (set NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER_ID)"
fi

(cd "$out" && shasum -a 256 "$(basename "$dmg")" > "$(basename "$dmg").sha256")
echo "==> $dmg"
