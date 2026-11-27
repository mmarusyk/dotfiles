#!/usr/bin/env bash
# Google Chrome. macOS: Homebrew cask. Ubuntu (x86_64 only):
# apps/chrome/ubuntu/install.sh installs Google's .deb, checked against the
# SHA256 in Google's apt index. The package then adds and maintains its own
# apt source, so updates and removal go through apt like any other package.
# shellcheck disable=SC2034  # app data, read by the engine
APT="google-chrome-stable"
CASK="google-chrome"

CHROME_REPO="https://dl.google.com/linux/chrome-stable/deb"
