#!/usr/bin/env bash
# Base tools that other apps rely on.
# shellcheck disable=SC2034  # app data, read by the engine
PROTECTED=true
APT="build-essential libssl-dev libncurses-dev curl wget unzip gnupg jq"
BREW="curl wget jq"
