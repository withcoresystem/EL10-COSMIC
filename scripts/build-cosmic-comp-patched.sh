#!/bin/bash
# SPDX-License-Identifier: MIT
# Build a patched cosmic-comp binary from a source SRPM.
# Usage:
#   ./scripts/build-cosmic-comp-patched.sh /path/to/cosmic-comp-*.src.rpm
#
# For a distributable RPM, see docs/BUILD-COSMIC-COMP-CAPSLOCK-PATCH.md section 4.
set -euo pipefail

PATCH="${PATCH:-$(cd "$(dirname "$0")" && pwd)/../patches/cosmic-comp-capslock-keymap.patch}"
SRPM="${1:-}"

if [ -z "$SRPM" ] || [ ! -f "$SRPM" ]; then
    echo "usage: $0 /path/to/cosmic-comp-*.src.rpm" >&2
    exit 2
fi
if [ ! -f "$PATCH" ]; then
    echo "patch not found: $PATCH" >&2
    exit 2
fi
if [ "$(id -u)" -eq 0 ]; then
    echo "run as a normal user (rpmbuild uses ~/rpmbuild)" >&2
    exit 1
fi

echo "== SRPM: $SRPM"
rpm -i --replacefiles "$SRPM"
rpmbuild -bp "$HOME/rpmbuild/SPECS/cosmic-comp.spec" >/dev/null

SRC=$(find "$HOME/rpmbuild/BUILD" -maxdepth 3 -type f -name Cargo.toml \
      -path '*cosmic-comp*' -printf '%h\n' | head -1)
if [ -z "$SRC" ]; then
    echo "could not locate the cosmic-comp source tree under ~/rpmbuild/BUILD" >&2
    exit 3
fi

echo "== Source: $SRC"
cd "$SRC"
echo "== Applying patch"
patch -p1 --dry-run < "$PATCH"
patch -p1 < "$PATCH"

echo "== Building (release)"
if [ -d vendor ] && [ -f .cargo/config.toml ]; then
    CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-$(nproc)}" \
        cargo build --release --offline || {
        echo "offline build failed; retrying online" >&2
        mv .cargo/config.toml .cargo/config.toml.vendor
        CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-$(nproc)}" \
            CARGO_PROFILE_RELEASE_DEBUG=0 cargo build --release
    }
else
    CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-$(nproc)}" \
        CARGO_PROFILE_RELEASE_DEBUG=0 cargo build --release
fi

BIN="$SRC/target/release/cosmic-comp"
echo
echo "binary: $BIN"
echo "sha256: $(sha256sum "$BIN" | awk '{print $1}')"
echo
echo "Test install (keep a backup first):"
echo "  sudo cp -a /usr/bin/cosmic-comp /usr/bin/cosmic-comp.orig"
echo "  sudo install -Dm755 '$BIN' /usr/bin/cosmic-comp"
echo "  sudo restorecon -v /usr/bin/cosmic-comp"
echo "  sudo reboot"
