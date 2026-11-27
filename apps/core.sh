#!/usr/bin/env bash
# Base tools that other apps rely on.
# shellcheck disable=SC2034  # app data, read by the engine
PROTECTED=true
APT="build-essential curl wget unzip gnupg"
BREW="curl wget"
