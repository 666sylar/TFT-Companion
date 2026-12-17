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

npm ci --no-fund --no-audit
cargo test --locked --manifest-path src-tauri/Cargo.toml --lib -- --test-threads=1
npm run tauri -- build --bundles app --config src-tauri/tauri.fork.conf.json -- --locked

# Sign with a fixed local certificate. macOS ties the Screen Recording permission to it, so the
# permission survives rebuilds (an ad-hoc signature changes with every build).
if ! security find-certificate -c "$SIGN_ID" >/dev/null 2>&1; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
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
  security import "$TMP/id.p12" -P "$P12_PASS" -T /usr/bin/codesign
fi
codesign --force --sign "$SIGN_ID" --preserve-metadata=identifier,entitlements,flags "$APP"
codesign --verify --deep --strict "$APP"

if pgrep -f "$DEST/Contents/MacOS/" >/dev/null; then
  echo "Quit HexForge first, then run this script again." >&2
  exit 1
fi
rm -rf "$DEST"
ditto "$APP" "$DEST"
rm -rf "$APP"  # otherwise Spotlight lists the build copy as a second app
echo "Installed: $DEST"
