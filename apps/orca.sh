#!/usr/bin/env bash
# Orca, the IDE for running coding agents in git worktrees. macOS: the
# project's Homebrew tap. Ubuntu: apps/orca/ubuntu/*.sh install the .deb of the
# latest release, checked against the SHA-512 in the release's manifest.
# The package is orca-ide; Ubuntu's `orca` package is the GNOME screen reader.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(git)
APT="orca-ide"
BREW_TAP="stablyai/orca"
CASK="stablyai/orca/orca"

ORCA_RELEASES="https://github.com/stablyai/orca/releases"

# orca_latest: reads the latest release's manifest and sets ORCA_VERSION,
# ORCA_DEB and ORCA_SHA512 (base64) for this machine.
orca_latest() {
  local arch yml manifest
  case $DOTS_ARCH in
    x86_64 | amd64) arch=amd64 yml=latest-linux.yml ;;
    arm64 | aarch64) arch=arm64 yml=latest-linux-arm64.yml ;;
    *)
      log_error "Orca has no Linux build for $DOTS_ARCH"
      return 1
      ;;
  esac
  manifest=$(curl -fsSL "$ORCA_RELEASES/latest/download/$yml") || {
    log_error "cannot read $ORCA_RELEASES/latest/download/$yml"
    return 1
  }
  ORCA_VERSION=$(awk '$1 == "version:" {print $2}' <<<"$manifest")
  ORCA_DEB="orca-ide_${ORCA_VERSION}_$arch.deb"
  ORCA_SHA512=$(awk -v deb="$ORCA_DEB" \
    '$1 == "-" {found = ($3 == deb)} found && $1 == "sha512:" {print $2; exit}' <<<"$manifest")
  if [ -z "$ORCA_VERSION" ] || [ -z "$ORCA_SHA512" ]; then
    log_error "$ORCA_DEB not found in Orca's release manifest"
    return 1
  fi
}

# orca_check_sha512 FILE BASE64: the manifest has base64, sha512sum prints hex.
orca_check_sha512() {
  local expected actual
  expected=$(printf '%s' "$2" | base64 -d | od -An -v -tx1 | tr -d ' \n')
  actual=$(sha512sum "$1" | cut -d' ' -f1)
  if [ "$actual" != "$expected" ]; then
    log_error "checksum mismatch for $1: expected $expected, got $actual"
    return 1
  fi
}

# orca_install_deb: downloads, checks and installs the release orca_latest found.
orca_install_deb() {
  local tmpd deb
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-orca.XXXXXX")
  chmod 755 "$tmpd" # apt reads the file as its own sandbox user
  deb="$tmpd/$ORCA_DEB"
  dots_fetch "$ORCA_RELEASES/download/v$ORCA_VERSION/$ORCA_DEB" "$deb" || {
    rm -rf "$tmpd"
    return 1
  }
  if [ "${DOTS_DRY_RUN:-false}" != true ] && ! orca_check_sha512 "$deb" "$ORCA_SHA512"; then
    rm -rf "$tmpd"
    return 1
  fi
  run chmod 644 "$deb"
  _dots_apt install -y "$deb"
  rm -rf "$tmpd"
}
