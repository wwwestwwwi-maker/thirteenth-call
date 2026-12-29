#!/bin/bash
# Build an unsigned IPA on a Mac (GitHub Actions macos-15 runner).
# Requires Xcode + XcodeGen (brew install xcodegen).
#
# Art is stored in the repo as base64 text in AssetsB64/ (binary files do
# not survive the snapshot push). This script decodes it into the app
# resources, copies the story, generates the AppIcon asset catalog,
# then builds with XcodeGen + xcodebuild.
set -euo pipefail
cd "$(dirname "$0")"

RES="ThirteenthCall/Resources"
mkdir -p "$RES/Assets" "$RES/Story"

# --- Story -------------------------------------------------------------
if [ ! -f Story/story.json ]; then
  echo "ERROR: Story/story.json is missing - the game would have no story." >&2
  exit 1
fi
cp Story/story.json "$RES/Story/story.json"

# --- Art: AssetsB64/*.b64 -> ThirteenthCall/Resources/Assets/<name> ----
shopt -s nullglob
# Local fallback: if raw art happens to sit in Assets/ (it cannot be pushed
# to the repo, but may exist in a local workspace), copy it first;
# decoded AssetsB64 files below overwrite same-named copies.
for f in Assets/*.jpg Assets/*.png; do
  cp "$f" "$RES/Assets/"
done
decoded=0
for f in AssetsB64/*.b64; do
  out="$RES/Assets/$(basename "$f" .b64)"
  # macOS base64 decodes with -D; fall back to GNU -d just in case.
  if ! base64 -D -i "$f" -o "$out" 2>/dev/null; then
    base64 -d "$f" > "$out"
  fi
  decoded=$((decoded + 1))
done
echo "Decoded $decoded asset(s) from AssetsB64/ into $RES/Assets/"
ls -la "$RES/Assets" || true

# --- App icon ----------------------------------------------------------
# Generated from the decoded AppIcon.png (must be 1024x1024, opaque).
# If it is absent, a dark placeholder is generated so the build succeeds.
ICON_SRC="$RES/Assets/AppIcon.png"
ICON_DIR="ThirteenthCall/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$ICON_DIR"

if [ ! -f "$ICON_SRC" ]; then
  echo "WARNING: AssetsB64/AppIcon.png.b64 not found, generating placeholder icon." >&2
  python3 - "$ICON_SRC" <<'PYEOF'
import struct, sys, zlib

size = 1024
rows = []
for y in range(size):
    # Dark blue-black gradient with a blood-red band near the bottom.
    if size * 0.78 < y < size * 0.82:
        r, g, b = 150, 25, 35
    else:
        v = int(10 + 26 * y / size)
        r, g, b = v // 2, v // 2, v
    rows.append(b"\x00" + bytes([r, g, b]) * size)
raw = b"".join(rows)

def chunk(kind, data):
    return (struct.pack(">I", len(data)) + kind + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))

png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(raw))
       + chunk(b"IEND", b""))
with open(sys.argv[1], "wb") as fh:
    fh.write(png)
PYEOF
fi

for size in 1024 180 167 152 120 87 80 76 60 58 40 29; do
  sips -z "$size" "$size" "$ICON_SRC" --out "$ICON_DIR/icon-$size.png" >/dev/null
done

cat > "$ICON_DIR/Contents.json" <<'JSONEOF'
{
  "images" : [
    { "filename" : "icon-1024.png", "idiom" : "ios-marketing", "scale" : "1x", "size" : "1024x1024" },
    { "filename" : "icon-180.png", "idiom" : "iphone", "scale" : "3x", "size" : "60x60" },
    { "filename" : "icon-120.png", "idiom" : "iphone", "scale" : "2x", "size" : "60x60" },
    { "filename" : "icon-120.png", "idiom" : "iphone", "scale" : "3x", "size" : "40x40" },
    { "filename" : "icon-80.png", "idiom" : "iphone", "scale" : "2x", "size" : "40x40" },
    { "filename" : "icon-87.png", "idiom" : "iphone", "scale" : "3x", "size" : "29x29" },
    { "filename" : "icon-58.png", "idiom" : "iphone", "scale" : "2x", "size" : "29x29" },
    { "filename" : "icon-60.png", "idiom" : "iphone", "scale" : "3x", "size" : "20x20" },
    { "filename" : "icon-40.png", "idiom" : "iphone", "scale" : "2x", "size" : "20x20" },
    { "filename" : "icon-167.png", "idiom" : "ipad", "scale" : "2x", "size" : "83.5x83.5" },
    { "filename" : "icon-152.png", "idiom" : "ipad", "scale" : "2x", "size" : "76x76" },
    { "filename" : "icon-76.png", "idiom" : "ipad", "scale" : "1x", "size" : "76x76" },
    { "filename" : "icon-58.png", "idiom" : "ipad", "scale" : "2x", "size" : "29x29" },
    { "filename" : "icon-29.png", "idiom" : "ipad", "scale" : "1x", "size" : "29x29" },
    { "filename" : "icon-40.png", "idiom" : "ipad", "scale" : "2x", "size" : "20x20" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSONEOF
echo "AppIcon.appiconset generated in $ICON_DIR"

# --- Build -------------------------------------------------------------
xcodegen generate

xcodebuild -project ThirteenthCall.xcodeproj \
  -scheme ThirteenthCall \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

APP="build/Build/Products/Release-iphoneos/ThirteenthCall.app"
test -d "$APP"
test -f "$APP/Resources/Story/story.json"
echo "Story in bundle: $APP/Resources/Story/story.json"
echo "Assets in bundle:"
find "$APP/Resources/Assets" -type f 2>/dev/null | sort || echo "  (none - placeholders will be shown)"
test -f "$APP/Assets.car"
echo "Asset catalog (icon) in bundle: $APP/Assets.car"

# Ad-hoc sign so signers that expect an existing signature (like the
# Expressive Keys build) can re-sign and install the app.
echo "Ad-hoc signing $APP"
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"
echo "Ad-hoc signature OK"

rm -rf Payload ThirteenthCall-unsigned.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -r ThirteenthCall-unsigned.ipa Payload
rm -rf Payload

echo "Done: ThirteenthCall-unsigned.ipa"
echo "Sign and install it with AltStore / SideStore / TrollStore."
