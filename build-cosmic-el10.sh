#!/bin/bash
# SPDX-License-Identifier: MIT
# Build COSMIC Epoch 1.12 core RPMs on RHEL/Alma/Rocky 10.3.
# Community script; review before running. Uses sudo for repo/deps.
set -u

SRC_DIR="${SRC_DIR:-$HOME/cosmic-srpms}"
LOG_DIR="${LOG_DIR:-$HOME/build-cosmic-logs}"
COPR_ID="copr:copr.fedorainfracloud.org:ligenix:enterprise-cosmic"
CHROOT="rhel+epel-10-$(uname -m)"

COSMIC_PKGS=${COSMIC_PKGS:-"
cosmic-comp cosmic-session cosmic-panel cosmic-files cosmic-applets
cosmic-settings cosmic-store cosmic-edit cosmic-term cosmic-launcher
cosmic-app-library cosmic-bg cosmic-notifications cosmic-osd cosmic-osk
cosmic-workspaces cosmic-greeter cosmic-initial-setup cosmic-randr
cosmic-screenshot cosmic-settings-daemon xdg-desktop-portal-cosmic
pop-launcher cosmic-player cosmic-monitor cosmic-idle cosmic-viewer
cosmic-icon-theme cosmic-wallpapers cosmic-epoch cosmic-config-fedora greetd
"}

if [ "$(id -u)" -eq 0 ]; then
  echo "Run as a normal user with sudo access, not as root." >&2
  exit 1
fi

. /etc/os-release
case "${ID:-}" in
  rhel)
    sudo subscription-manager repos \
      --enable "codeready-builder-for-rhel-10-$(uname -m)-rpms"
    sudo dnf install -y \
      https://dl.fedoraproject.org/pub/epel/epel-release-latest-10.noarch.rpm
    ;;
  almalinux|rocky)
    sudo dnf install -y epel-release
    sudo dnf config-manager --set-enabled crb
    ;;
  *)
    echo "Unsupported distro: ${ID:-unknown} (expected rhel/almalinux/rocky 10.3)" >&2
    exit 1
    ;;
esac

sudo dnf install -y dnf-plugins-core rpm-build rpmdevtools
rpmdev-setuptree
mkdir -p "$SRC_DIR" "$LOG_DIR"

echo "== Enabling COPR for SRPM download =="
sudo dnf copr enable -y ligenix/enterprise-cosmic "$CHROOT"

echo "== Downloading SRPMs =="
sudo dnf download --source --repo="$COPR_ID" --destdir "$SRC_DIR" $COSMIC_PKGS

echo "== Disabling COPR for build =="
sudo dnf config-manager --set-disabled "$COPR_ID"

echo "== Installing build dependencies =="
sudo dnf install -y \
  cargo rust cargo-rpm-macros just lld \
  gcc gcc-c++ make git pkgconf-pkg-config \
  systemd-devel mesa-libgbm-devel libseat-devel libdisplay-info-devel \
  libinput-devel wayland-devel libxkbcommon-devel libglvnd-devel pixman-devel \
  dbus-devel libdav1d-devel flatpak-devel appstream-devel libxmlb-devel \
  ostree-devel clang-devel pam-devel \
  gstreamer1-devel gstreamer1-plugins-base-devel

: > "$LOG_DIR/summary.txt"
for src in "$SRC_DIR"/*.src.rpm; do
  [ -f "$src" ] || continue
  name=$(basename "$src" | sed 's/-[0-9].*//')
  spec="$HOME/rpmbuild/SPECS/$name.spec"
  echo "=== $name ==="
  rpm -i --replacefiles "$src" >/dev/null 2>&1

  if [ ! -f "$spec" ]; then
    echo "$name NO_SPEC" | tee -a "$LOG_DIR/summary.txt"
    continue
  fi

  sudo dnf builddep -y "$spec" > "$LOG_DIR/$name.builddep.log" 2>&1
  bd=$?
  start=$(date +%s)
  rpmbuild -ba --define "debug_package %{nil}" "$spec" \
    > "$LOG_DIR/$name.build.log" 2>&1
  rc=$?
  wall=$(( $(date +%s) - start ))
  echo "$name builddep=$bd build=$rc wall=${wall}s" | tee -a "$LOG_DIR/summary.txt"
done

echo "== Done =="
echo "RPMs: $HOME/rpmbuild/RPMS/"
echo "Logs: $LOG_DIR/"
grep -E 'build=[^0]|NO_SPEC' "$LOG_DIR/summary.txt" || true
