#!/usr/bin/env bash
# =========================================================================
# TCV SRT Fixer - Build Signed .zxp Package for Adobe Premiere Pro
# =========================================================================
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

# Read version from CSXS/manifest.xml
VERSION="$(sed -n 's/.*ExtensionBundleVersion="\([^"]*\)".*/\1/p' CSXS/manifest.xml | head -n 1)"
VERSION="${VERSION:-1.0.0}"

OUT_DIR="$DIR/dist"
OUT_ZXP="$OUT_DIR/TCV-SRT-Fixer-v${VERSION}.zxp"
CACHE_DIR="$DIR/.cache"
ZXP_BIN="${ZXPSIGNCMD:-$CACHE_DIR/ZXPSignCmd}"

mkdir -p "$OUT_DIR" "$CACHE_DIR"

# Locate or download official Adobe ZXPSignCmd (macOS)
if ! command -v "$ZXP_BIN" >/dev/null 2>&1 && [ ! -x "$ZXP_BIN" ]; then
    if command -v ZXPSignCmd >/dev/null 2>&1; then
        ZXP_BIN="$(command -v ZXPSignCmd)"
    else
        echo "Downloading Adobe ZXPSignCmd (4.1.3 macOS)..."
        curl -fsSL "https://raw.githubusercontent.com/Adobe-CEP/CEP-Resources/master/ZXPSignCMD/4.1.3/macOS/ZXPSignCmd" -o "$ZXP_BIN"
        chmod +x "$ZXP_BIN"
    fi
fi

# Stage clean extension payload (no .DS_Store, no installers, no .git)
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

PAYLOAD_DIR="$STAGE_DIR/payload"
mkdir -p "$PAYLOAD_DIR"
cp -R "$DIR/CSXS" "$PAYLOAD_DIR/"
cp -R "$DIR/css" "$PAYLOAD_DIR/"
cp -R "$DIR/js" "$PAYLOAD_DIR/"
cp -R "$DIR/jsx" "$PAYLOAD_DIR/"
cp "$DIR/index.html" "$PAYLOAD_DIR/"
find "$PAYLOAD_DIR" -name '.DS_Store' -delete

# Generate ephemeral self-signed P12 cert (never committed)
CERT_PATH="$STAGE_DIR/tcv-selfsigned.p12"
CERT_PASS="$(openssl rand -hex 16)"

"$ZXP_BIN" -selfSignedCert US CA "TCV Studio" "TCV SRT Fixer" "$CERT_PASS" "$CERT_PATH" -validityDays 3650

# Sign and timestamp the .zxp
TSA_URL="${ZXP_TSA_URL:-http://timestamp.apple.com/ts01}"
rm -f "$OUT_ZXP"
"$ZXP_BIN" -sign "$PAYLOAD_DIR" "$OUT_ZXP" "$CERT_PATH" "$CERT_PASS" -tsa "$TSA_URL"

# Verify signature
"$ZXP_BIN" -verify "$OUT_ZXP" -certInfo

echo ""
echo "[SUCCESS] Built & verified: $OUT_ZXP"
