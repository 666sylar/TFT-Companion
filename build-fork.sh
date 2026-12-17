#!/usr/bin/env bash
# Builds "HexForge.app" and installs it to /Applications.
# Uses the Rust toolchain in .toolchain/ when present, otherwise the system one.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"
if [ -d "$ROOT/.toolchain" ]; then
  export RUSTUP_HOME="$ROOT/.toolchain/rustup" CARGO_HOME="$ROOT/.toolchain/cargo"
  export PATH="$CARGO_HOME/bin:$PATH"
fi
APP="$ROOT/src-tauri/target/release/bundle/macos/HexForge.app"
DEST="/Applications/HexForge.app"
SIGN_ID="HexForge Fork Local Signing"
KEYCHAIN="$HOME/Library/Keychains/hexforge-signing.keychain-db"

npm ci --no-fund --no-audit
cargo test --locked --manifest-path src-tauri/Cargo.toml --lib -- --test-threads=1
npm run tauri -- build --bundles app --config src-tauri/tauri.fork.conf.json -- --locked

# Sign with a fixed local certificate. macOS ties the Screen Recording permission to it, so the
# permission survives rebuilds (an ad-hoc signature changes with every build).
# The key has its own password-protected keychain, locked except while signing: otherwise any
# program could sign itself as HexForge and inherit that permission.
TMP="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP"
  [ ! -f "$KEYCHAIN" ] || security lock-keychain "$KEYCHAIN"
}
trap cleanup EXIT
if [ ! -f "$KEYCHAIN" ]; then
  echo "Choose a password for the signing keychain in the macOS dialog."
  security create-keychain -P "$KEYCHAIN"
fi
if ! security find-certificate -c "$SIGN_ID" "$KEYCHAIN" >/dev/null 2>&1; then
  P12_PASS="$(uuidgen)"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config /dev/stdin \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $SIGN_ID
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
  /usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -name "$SIGN_ID" -passout "pass:$P12_PASS" -out "$TMP/id.p12"
  security import "$TMP/id.p12" -k "$KEYCHAIN" -P "$P12_PASS" -x -T /usr/bin/codesign
  security lock-keychain "$KEYCHAIN"
fi
echo "Enter the signing keychain password in the macOS dialog."
codesign --force --sign "$SIGN_ID" --keychain "$KEYCHAIN" \
  --preserve-metadata=identifier,entitlements,flags "$APP"
security lock-keychain "$KEYCHAIN"
codesign --verify --deep --strict "$APP"

if pgrep -f "$DEST/Contents/MacOS/" >/dev/null; then
  echo "Quit HexForge first, then run this script again." >&2
  exit 1
fi
rm -rf "$DEST"
ditto "$APP" "$DEST"
rm -rf "$APP"  # otherwise Spotlight lists the build copy as a second app
echo "Installed: $DEST"
