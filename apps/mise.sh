#!/usr/bin/env bash
# mise, the tool version manager. Ubuntu uses mise's official apt repo.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core)
APT="mise"
APT_KEY="https://mise.jdx.dev/gpg-key.pub"
APT_REPO="deb [signed-by=%KEY% arch=%ARCH%] https://mise.jdx.dev/deb stable main"
BREW="mise"
