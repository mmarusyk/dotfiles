#!/usr/bin/env bash
# rtk, the token-saving CLI proxy for Claude Code, with
# ~/.config/rtk/config.toml. macOS: Homebrew. Ubuntu: apps/rtk/ubuntu/*.sh
# install a pinned release into ~/.local/bin (no sudo). The Claude Code hook
# lives in configs/claude, so `rtk init` is not needed.
# shellcheck disable=SC2034  # app data, read by the engine
BREW="rtk"

# Pinned release; the checksums come from the release's checksums.txt.
RTK_VERSION="v1.2.1"
RTK_SHA256_X86_64="75f64525711be935657a6b228d929c24bd9d1ab7d640ea374a8b913e5b5bac05"
RTK_SHA256_AARCH64="cae1a911eda9e898dbb90039436e9d53922b20afb1e3e4ae341f749eb62b7781"
RTK_BIN="$HOME/.local/bin/rtk"

# rtk_install_pinned: downloads, checks and installs RTK_VERSION to RTK_BIN.
rtk_install_pinned() {
  local arch sha tmpd
  case $DOTS_ARCH in
    x86_64 | amd64) arch=x86_64 sha=$RTK_SHA256_X86_64 ;;
    arm64 | aarch64) arch=aarch64 sha=$RTK_SHA256_AARCH64 ;;
    *)
      log_error "rtk has no build for $DOTS_ARCH"
      return 1
      ;;
  esac
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-rtk.XXXXXX")
  dots_fetch "https://github.com/rtk-ai/rtk/releases/download/$RTK_VERSION/rtk-$arch-unknown-linux-musl.tar.gz" \
    "$tmpd/rtk.tar.gz" "$sha" || {
    rm -rf "$tmpd"
    return 1
  }
  run tar -xzf "$tmpd/rtk.tar.gz" -C "$tmpd"
  run mkdir -p "$(dirname "$RTK_BIN")"
  run install -m 755 "$tmpd/rtk" "$RTK_BIN"
  rm -rf "$tmpd"
}
