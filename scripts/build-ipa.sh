#!/usr/bin/env bash
# Build a Release iOS app with signing disabled, then ad-hoc sign it so the
# App Group entitlement is visible to Sideloadly, SideStore, and AltStore.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen is not installed. On the Mac runner this script expects 'brew install xcodegen' first."
  exit 1
fi

echo "==> Generate the Xcode project"
xcodegen generate --spec project.yml

echo "==> Toolchain"
xcodebuild -version
xcode-select -p

echo "==> Unit tests"
# The test bundle runs on the Mac, so it needs an ad-hoc signature. The iPhone
# build below still uses CODE_SIGNING_ALLOWED=NO.
xcodebuild test \
  -project Clipstash.xcodeproj \
  -scheme ClipstashTests \
  -destination "platform=macOS" \
  -derivedDataPath "$ROOT/build/tests" \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO

echo "==> Release build (no Apple signing)"
xcodebuild \
  -project Clipstash.xcodeproj \
  -scheme Clipstash \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$ROOT/build/release" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build

APP="$(find "$ROOT/build/release/Build/Products" -maxdepth 2 -type d -name "Clipstash.app" | head -n 1)"
if [[ -z "${APP}" || ! -d "${APP}" ]]; then
  echo "Couldn't find Clipstash.app"
  find "$ROOT/build/release/Build/Products" -maxdepth 3 -type d | head -n 50
  exit 1
fi
echo "App bundle: ${APP}"

KEYBOARD="${APP}/PlugIns/ClipstashKeyboard.appex"
SHARE="${APP}/PlugIns/ClipstashShare.appex"
test -d "${KEYBOARD}"
test -d "${SHARE}"
test -f "${APP}/Clipstash"
test -f "${KEYBOARD}/ClipstashKeyboard"
test -f "${SHARE}/ClipstashShare"

STAGE="$(mktemp -d)"
trap 'rm -rf "${STAGE}"' EXIT
mkdir -p "${STAGE}/Payload"
cp -R "${APP}" "${STAGE}/Payload/Clipstash.app"
PACKAGED="${STAGE}/Payload/Clipstash.app"

echo "==> Drop Shortcuts training data that is pinned to the build-time bundle ID"
# root.ssu.yaml records bundleIdentifier app.clipstash.ios. Sideloadly replaces
# the bundle ID, and linkd then does not attach those shortcuts to the install.
# extract.actionsdata has no bundle ID. The app donates the shortcut at launch.
rm -rf "${PACKAGED}/Metadata.appintents/nlu"
rm -f "${PACKAGED}/Metadata.appintents/root.ssu.yaml"

echo "==> Ad-hoc sign so re-signers can see the App Group"
# Inside out: extensions first, then the app. This is not an Apple Developer signature.
xattr -cr "${PACKAGED}" || true
codesign -f -s - --entitlements "$ROOT/Shared/Clipstash.entitlements" "${PACKAGED}/PlugIns/ClipstashKeyboard.appex"
codesign -f -s - --entitlements "$ROOT/Shared/Clipstash.entitlements" "${PACKAGED}/PlugIns/ClipstashShare.appex"
codesign -f -s - --entitlements "$ROOT/Shared/Clipstash.entitlements" "${PACKAGED}"

echo "==> Check the package"
python3 - "$PACKAGED" << 'PY'
import pathlib, plistlib, subprocess, sys
app = pathlib.Path(sys.argv[1])
bundles = [app, app / "PlugIns" / "ClipstashKeyboard.appex", app / "PlugIns" / "ClipstashShare.appex"]
for bundle in bundles:
    subprocess.run(["codesign", "--verify", "--strict", str(bundle)], check=True)
    result = subprocess.run(
        ["codesign", "-d", "--entitlements", "-", "--xml", str(bundle)],
        check=True, capture_output=True,
    )
    entitlements = plistlib.loads(result.stdout)
    groups = entitlements.get("com.apple.security.application-groups", [])
    if groups != ["group.app.clipstash.shared"]:
        raise SystemExit(f"{bundle.name} is missing the App Group entitlement: {groups!r}")
    keychain = entitlements.get("keychain-access-groups", [])
    if not any("com.clipstash.shared" in str(item) for item in keychain):
        raise SystemExit(f"{bundle.name} is missing the shared keychain group: {keychain!r}")
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    minimum = info.get("MinimumOSVersion", "")
    if not str(minimum).startswith("17"):
        raise SystemExit(f"{bundle.name} MinimumOSVersion is {minimum!r}")
keyboard = plistlib.loads((app / "PlugIns" / "ClipstashKeyboard.appex" / "Info.plist").read_bytes())
share = plistlib.loads((app / "PlugIns" / "ClipstashShare.appex" / "Info.plist").read_bytes())
if keyboard["NSExtension"]["NSExtensionPointIdentifier"] != "com.apple.keyboard-service":
    raise SystemExit("Keyboard extension point is wrong")
if keyboard["NSExtension"]["NSExtensionAttributes"].get("RequestsOpenAccess") is not True:
    raise SystemExit("Keyboard does not request Full Access")
if share["NSExtension"]["NSExtensionPointIdentifier"] != "com.apple.share-services":
    raise SystemExit("Share extension point is wrong")
import json
actions_path = app / "Metadata.appintents" / "extract.actionsdata"
if not actions_path.is_file() or actions_path.stat().st_size < 100:
    raise SystemExit("Metadata.appintents/extract.actionsdata is missing or empty")
metadata = json.loads(actions_path.read_text())
action = metadata.get("actions", {}).get("SaveClipboardIntent")
if not isinstance(action, dict):
    raise SystemExit("SaveClipboardIntent is not in extract.actionsdata")
if action.get("isDiscoverable") is not True:
    raise SystemExit("SaveClipboardIntent is not discoverable")
shortcuts = metadata.get("autoShortcuts") or []
phrases = [
    phrase.get("key", "")
    for shortcut in shortcuts
    for phrase in (shortcut.get("phraseTemplates") or [])
]
if not any("applicationName" in phrase for phrase in phrases):
    raise SystemExit(f"App Shortcut phrases do not include the app name: {phrases}")
mangled = action.get("mangledTypeName") or ""
provider = metadata.get("autoShortcutProviderMangledName") or ""
if not mangled or not provider:
    raise SystemExit("App Intents metadata is missing mangled type names")
binary = (app / "Clipstash").read_bytes()
if mangled.encode() not in binary:
    raise SystemExit(f"{mangled} is not in the app binary, so Shortcuts cannot resolve the intent")
if provider.encode() not in binary:
    raise SystemExit(f"{provider} is not in the app binary, so the App Shortcut is not registered")
if (app / "Metadata.appintents" / "extract.packagedata").exists():
    raise SystemExit("extract.packagedata suppresses App Shortcuts")
ssu = app / "Metadata.appintents" / "root.ssu.yaml"
if ssu.exists() and "app.clipstash.ios" in ssu.read_text():
    raise SystemExit("root.ssu.yaml still pins bundle ID app.clipstash.ios, which Sideloadly changes")
print("Save Clipboard is in the App Intents metadata and in the app binary.")
print("Extensions, App Group entitlement, and iOS 17 are present.")
PY

IPA="${ROOT}/Clipstash.ipa"
rm -f "${IPA}"
(cd "${STAGE}" && zip -qry "${IPA}" Payload)
unzip -l "${IPA}" | head -n 40
echo "Wrote ${IPA}"
