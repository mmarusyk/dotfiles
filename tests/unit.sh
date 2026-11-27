#!/usr/bin/env bash
# Runs the bats unit tests in the bash:<version> containers, so the engine is
# tested under bash 3.2 (stock macOS) and bash 5.
# Usage: tests/unit.sh [bash-version...]   (default: 3.2 5.2)
# Needs docker or podman (set CONTAINER_ENGINE to choose).
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
engine=${CONTAINER_ENGINE:-$(command -v docker || command -v podman || true)}
if [ -z "$engine" ]; then
  echo "tests/unit.sh needs docker or podman" >&2
  exit 1
fi

bats_version=v1.11.1
bats_dir=${TMPDIR:-/tmp}/dots-bats-$bats_version
if [ ! -d "$bats_dir" ]; then
  git clone --quiet --depth 1 --branch "$bats_version" https://github.com/bats-core/bats-core.git "$bats_dir"
fi

versions=("$@")
if [ "${#versions[@]}" -eq 0 ]; then versions=(3.2 5.2); fi

for v in "${versions[@]}"; do
  echo "== bash $v"
  "$engine" run --rm --user "$(id -u):$(id -g)" -v "$root:/repo:ro" -v "$bats_dir:/bats:ro" -w /repo \
    "docker.io/library/bash:$v" bash /bats/bin/bats tests/unit
done
