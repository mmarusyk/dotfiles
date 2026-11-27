#!/usr/bin/env bash
# Idempotency test in a fresh ubuntu:24.04 container, as a non-root user with
# passwordless sudo and a test .env:
#   1. install --yes twice; the second run must show 0 changed and 0 failed
#   2. status must exit 0
#   3. delete --yes twice; the second run must show 0 changed and 0 failed
# It covers every app except the snap ones (vscode, ghostty, obsidian):
# snapd needs systemd, which containers don't run.
# Usage: tests/idempotency.sh   (needs docker or podman; set CONTAINER_ENGINE to choose)
set -euo pipefail

if [ "${1:-}" != --inside ]; then
  root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
  engine=${CONTAINER_ENGINE:-$(command -v docker || command -v podman || true)}
  if [ -z "$engine" ]; then
    echo "tests/idempotency.sh needs docker or podman" >&2
    exit 1
  fi
  exec "$engine" run --rm -v "$root:/src:ro" docker.io/library/ubuntu:24.04 \
    bash /src/tests/idempotency.sh --inside
fi

# --- inside the container, as root -------------------------------------------
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq sudo >/dev/null
useradd -m -s /bin/bash tester
echo 'tester ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/tester
chmod 440 /etc/sudoers.d/tester

repo=/home/tester/.dotfiles
cp -a /src "$repo"
rm -rf "$repo/tmp" "$repo/.env"
printf 'DOTS_NAME="Test User"\nDOTS_EMAIL="test@example.com"\n' >"$repo/.env"
chown -R tester: "$repo"

apps="core ssh git zsh fonts mise nodejs bun dotnet ruby elixir rtk claude docker chrome"
failures=0
out=/tmp/dots-test
mkdir -p "$out"

# dots NAME ARGS...: runs bin/dots as tester, keeps the output in $out/NAME.
dots() {
  local name=$1 rc=0
  shift
  echo
  echo "=== dots $*"
  su - tester -s /bin/bash -c "cd ~/.dotfiles && bin/dots $*" >"$out/$name" 2>&1 || rc=$?
  cat "$out/$name"
  echo "--- exit $rc"
  return "$rc"
}

check() { # DESCRIPTION COMMAND...
  if "${@:2}"; then
    echo "PASS: $1"
  else
    echo "FAIL: $1"
    failures=$((failures + 1))
  fi
}

clean_summary() { grep '^Summary:' "$out/$1" | grep ' 0 changed · 0 failed' >/dev/null; }

check "first install succeeds" dots install1 install --yes $apps
check "second install succeeds" dots install2 install --yes $apps
check "second install shows 0 changed and 0 failed" clean_summary install2
check "status reports everything installed and linked" dots status status $apps
check "first delete succeeds" dots delete1 delete --yes $apps
check "second delete succeeds" dots delete2 delete --yes $apps
check "second delete shows 0 changed and 0 failed" clean_summary delete2

echo
if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "all checks passed"
