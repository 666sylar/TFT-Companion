#!/usr/bin/env bash
# Builds "HexForge.app" and installs it to ~/Applications.
# Uses the Rust toolchain in .toolchain/ when present, otherwise the system one.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"
if [ -d "$ROOT/.toolchain" ]; then
  export RUSTUP_HOME="$ROOT/.toolchain/rustup" CARGO_HOME="$ROOT/.toolchain/cargo"
  export PATH="$CARGO_HOME/bin:$PATH"
fi
APP="$ROOT/src-tauri/target/release/bundle/macos/HexForge.app"
DEST="$HOME/Applications/HexForge.app"

npm ci --no-fund --no-audit
cargo test --locked --manifest-path src-tauri/Cargo.toml --lib -- --test-threads=1
npm run tauri -- build --bundles app --config src-tauri/tauri.fork.conf.json -- --locked
codesign --verify --deep --strict "$APP"

if pgrep -f "$DEST/Contents/MacOS/" >/dev/null; then
  echo "Quit HexForge first, then run this script again." >&2
  exit 1
fi
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$APP" "$DEST"
rm -rf "$APP"  # otherwise Spotlight lists the build copy as a second app
echo "Installed: $DEST"
