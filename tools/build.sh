#!/bin/bash
# Build inside the Fedora arm64 toolchain container (same stack as the other
# Mechanix Flutter apps' CI), using Apple's `container` by default.
#
#   tools/build.sh test       flutter analyze + unit/widget tests
#   tools/build.sh bundle     release build            -> stage/bundle
#   tools/build.sh rpm        release build + nfpm     -> dist/*.rpm
#
# Env: RUNTIME (container|podman|docker), PKG_RELEASE (default 1.dev)
set -euo pipefail
cd "$(dirname "$0")/.."

RUNTIME="${RUNTIME:-container}"
IMAGE=mechanix-flutter-build
MODE="${1:-rpm}"
RUN_ARGS=(--arch arm64)
[ "$RUNTIME" = container ] && RUN_ARGS+=(--cpus 8 --memory 8G)

if ! $RUNTIME image inspect "$IMAGE" >/dev/null 2>&1; then
  $RUNTIME build --arch arm64 -t "$IMAGE" -f tools/Containerfile tools
fi

# Build on container-local storage (the macOS mount can't hold the Flutter
# SDK's symlinks); the source is copied in and the results copied back out.
SCRIPT='set -euxo pipefail
rm -rf /build && mkdir /build
cd /src && tar --exclude=./stage --exclude=./dist --exclude=./.git \
  --exclude=./elinux/flutter/ephemeral --exclude=./.dart_tool --exclude=./build -cf - . | tar -xf - -C /build
cd /build
flutter-elinux pub get
'
case "$MODE" in
  test)
    SCRIPT+='flutter-elinux analyze
flutter-elinux test
';;
  bundle|rpm)
    SCRIPT+='flutter-elinux build elinux --release
mkdir stage && cp -a build/elinux/arm64/release/bundle stage/bundle
rm -rf /out/stage/* && cp -r --no-preserve=all stage/. /out/stage/
';;
  *) echo "usage: $0 test|bundle|rpm" >&2; exit 1;;
esac
if [ "$MODE" = rpm ]; then
  SCRIPT+='mkdir -p /out/dist && rm -f /out/dist/*.rpm
PKG_ARCH=arm64 PKG_VERSION="$(grep -oP "^version:\s*\K[^+\s]+" pubspec.yaml)" PKG_RELEASE="'"${PKG_RELEASE:-1.dev}"'" \
  nfpm package --packager rpm --config packaging/nfpm/nfpm.yaml --target /out/dist/
ls -lh /out/dist
'
fi

mkdir -p stage dist
$RUNTIME run --rm "${RUN_ARGS[@]}" \
  -v "$PWD":/src:ro -v "$PWD/stage":/out/stage -v "$PWD/dist":/out/dist \
  "$IMAGE" bash -c "$SCRIPT"
