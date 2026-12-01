#!/bin/bash
# SPDX-License-Identifier: MIT
# Verify that COSMIC SRPM source tarballs match their upstream archives.
# Usage: ./scripts/verify-provenance.sh [SRPM_DIR] [REPORT_TSV]
# Requires: rpm, rpm2cpio, cpio, curl, sha256sum, tar
set -u

SRC_DIR="${1:-$HOME/cosmic-srpms}"
OUT="${2:-$PWD/provenance-report.tsv}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if ! command -v rpm2cpio >/dev/null || ! command -v cpio >/dev/null; then
  echo "rpm2cpio/cpio not found; install rpm and cpio" >&2
  exit 1
fi
if [ ! -d "$SRC_DIR" ]; then
  echo "SRPM dir not found: $SRC_DIR" >&2
  exit 1
fi

printf 'package\tversion\tsource_file\tsha_srpm\tsha_upstream\tmatch\tpatches\tpatch_list\tsource_url\tcommit\n' > "$OUT"

total=0; match=0; mismatch=0; nourl=0; nosrc=0; patched=0

for srpm in "$SRC_DIR"/*.src.rpm; do
  [ -f "$srpm" ] || continue
  pkg=$(rpm -qp --qf '%{NAME}' "$srpm" 2>/dev/null)
  [ -n "$pkg" ] || pkg=$(basename "$srpm" | sed 's/-[0-9].*//')
  ver=$(rpm -qp --qf '%{VERSION}' "$srpm" 2>/dev/null)
  dir="$WORK/$pkg"
  mkdir -p "$dir"
  ( cd "$dir" && rpm2cpio "$srpm" | cpio -idm --quiet 2>/dev/null )

  spec=$(ls "$dir"/*.spec 2>/dev/null | head -1)
  if [ -z "$spec" ]; then
    printf '%s\t%s\t-\t-\t-\tNO_SPEC\t-\t-\t-\t-\n' "$pkg" "${ver:--}" >> "$OUT"
    total=$((total+1)); nosrc=$((nosrc+1))
    continue
  fi

  version=$(awk -F': *' '/^Version:/{print $2; exit}' "$spec")
  source0=""
  if command -v rpmspec >/dev/null; then
    source0=$(rpmspec -P "$spec" 2>/dev/null | sed -n 's/^Source0:[[:space:]]*//p' | head -1)
  fi
  [ -n "$source0" ] || source0=$(sed -n 's/^Source0:[[:space:]]*//p' "$spec" | head -1)
  source0=$(echo "$source0" | sed "s/%{version_no_tilde}/$version/g; s/%{version}/$version/g; s/%{name}/$pkg/g")
  commit=$(awk '/^%global commit /{print $3; exit}' "$spec")
  patches=$(grep -cE '^Patch[0-9]*:' "$spec" 2>/dev/null || true)
  patch_list=$(grep -E '^Patch[0-9]*:' "$spec" 2>/dev/null | sed 's/^Patch[0-9]*:[[:space:]]*//' | paste -sd, -)

  srcfile=$(ls "$dir"/*.tar.* 2>/dev/null | grep -v '/vendor-' | head -1)
  if [ -z "$srcfile" ]; then
    printf '%s\t%s\t-\t-\t-\tNO_SOURCE\t%s\t%s\t%s\t%s\n' \
      "$pkg" "${version:--}" "$patches" "$patch_list" "$source0" "$commit" >> "$OUT"
    total=$((total+1)); nosrc=$((nosrc+1))
    continue
  fi

  sha_srpm=$(sha256sum "$srcfile" | awk '{print $1}')
  sha_up="NO_URL"
  if [[ "$source0" == http://* || "$source0" == https://* ]]; then
    if curl -fsSL --retry 2 -o "$dir/upstream.tar" "$source0" 2>/dev/null; then
      sha_up=$(sha256sum "$dir/upstream.tar" | awk '{print $1}')
    else
      sha_up="DOWNLOAD_FAIL"
    fi
  fi

  m=NO
  if [ "$sha_up" = "NO_URL" ]; then
    m=NO_URL
  elif [ "$sha_up" = "DOWNLOAD_FAIL" ]; then
    m=DOWNLOAD_FAIL
  elif [ "$sha_srpm" = "$sha_up" ]; then
    m=YES
  fi

  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$pkg" "${version:--}" "$(basename "$srcfile")" "$sha_srpm" "$sha_up" \
    "$m" "$patches" "$patch_list" "$source0" "$commit" >> "$OUT"

  total=$((total+1))
  case "$m" in
    YES) match=$((match+1)) ;;
    NO|DOWNLOAD_FAIL) mismatch=$((mismatch+1)) ;;
    NO_URL) nourl=$((nourl+1)) ;;
  esac
  [ "${patches:-0}" -gt 0 ] && patched=$((patched+1))
done

echo "Report: $OUT"
echo "total=$total match=$match mismatch_or_download_fail=$mismatch no_url=$nourl no_source=$nosrc with_patches=$patched"
column -t -s $'\t' "$OUT" 2>/dev/null || cat "$OUT"
