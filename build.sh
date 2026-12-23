#!/bin/sh
# Builds dist/oops-monitor for this machine with the flags from the benchmark.
set -eu
cd "$(dirname "$0")"
mkdir -p dist
case "$(uname -s)" in
  Linux)
    arch=$(uname -m)
    target="$arch-unknown-linux-musl"
    name=$(echo "$target" | tr - _)
    upper=$(echo "$name" | tr '[:lower:]' '[:upper:]')
    command -v musl-gcc >/dev/null || { echo "Install musl-tools first." >&2; exit 2; }
    rustup target add "$target" >/dev/null 2>&1 || true
    env "CC_$name=musl-gcc" "CARGO_TARGET_${upper}_LINKER=musl-gcc" \
      "CARGO_TARGET_${upper}_RUSTFLAGS=-Ctarget-feature=+crt-static -Crelocation-model=static" \
      cargo build --locked --release --target "$target"
    cp "target/$target/release/oops-monitor" dist/oops-monitor
    ;;
  Darwin)
    flags="-Clink-arg=-Wl,-dead_strip_dylibs"
    flags="$flags -Clink-arg=-Wl,-delay_framework,Security"
    flags="$flags -Clink-arg=-Wl,-delay_framework,CoreFoundation"
    MACOSX_DEPLOYMENT_TARGET=15.0 RUSTFLAGS=$flags cargo build --locked --release
    cp target/release/oops-monitor dist/oops-monitor
    ;;
  *)
    echo "This script supports Linux and macOS." >&2
    exit 2
    ;;
esac
ls -l dist/oops-monitor
