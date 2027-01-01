#!/usr/bin/env bash
# Idempotency test in a fresh ubuntu:26.04 container, as a non-root user with
# passwordless sudo and a test .env:
#   1. install --yes twice; the second run must show 0 changed and 0 failed
#   2. status must exit 0
#   3. rust works: rustc, cargo, pkg-config, a crate that links OpenSSL, and
#      rustc on the PATH of a zsh login shell; deleting rust alone keeps mise
#      and the shared build tools
#   4. delete --yes twice; the second run must show 0 changed and 0 failed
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
  exec "$engine" run --rm -v "$root:/src:ro" docker.io/library/ubuntu:26.04 \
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
# Let ssh-keygen prompt for a test passphrase without a terminal.
printf '#!/bin/sh\necho test-passphrase\n' >"$repo/askpass"
chmod 700 "$repo/askpass"
printf 'SSH_ASKPASS_REQUIRE=force\nSSH_ASKPASS=%s/askpass\n' "$repo" >>"$repo/.env"
chown -R tester: "$repo"

apps="core ssh git zsh fonts mise nodejs bun dotnet ruby elixir rust orca rtk claude codex chrome docker kvm"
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

# as_tester SCRIPT: runs SCRIPT in a login shell as tester.
as_tester() { su - tester -s /bin/bash -c "$1"; }

ssh_key() {
  as_tester 'grep -q "^ecdsa-sha2-nistp521 .* test@example.com$" ~/.ssh/id_ecdsa.pub &&
    ! ssh-keygen -y -P "" -f ~/.ssh/id_ecdsa >/dev/null 2>&1 &&
    ssh-keygen -y -P test-passphrase -f ~/.ssh/id_ecdsa >/dev/null'
}

rust_toolchain() { as_tester 'mise x -- rustc --version && mise x -- cargo --version'; }
rust_status_version() { grep -E '^rust +yes +[0-9]+\.[0-9]+\.[0-9]+' "$out/status" >/dev/null; }
rust_build_deps() { as_tester 'pkg-config --modversion openssl && cc --version >/dev/null'; }
rust_openssl_crate() {
  as_tester 'set -e; rm -rf /tmp/ossl; cd /tmp && mise x -- cargo new --quiet ossl && cd ossl
    mise x -- cargo add --quiet openssl && mise x -- cargo build --quiet'
}
rust_zsh_path() { as_tester "zsh -lic 'command -v rustc && command -v cargo'"; }
rust_gone() { [ -z "$(as_tester 'mise ls --global --installed rust 2>/dev/null')" ]; }
docker_plugins() { as_tester 'docker compose version && docker buildx version'; }
docker_source_gone() { [ ! -e /etc/apt/sources.list.d/docker.sources ] && [ ! -e /etc/apt/keyrings/docker.asc ]; }
docker_group_left() { ! id -nG tester | tr ' ' '\n' | grep -x docker >/dev/null; }
kvm_libvirt_gone() {
  local p
  for p in libvirt-daemon-system libvirt-clients virtinst virt-manager; do
    if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep 'install ok installed' >/dev/null; then return 1; fi
  done
  if id -nG tester | tr ' ' '\n' | grep -x libvirt >/dev/null; then return 1; fi
}
kvm_qemu_kept() { dpkg -s qemu-system-x86 qemu-utils ovmf >/dev/null; }
mise_and_build_tools_kept() {
  as_tester 'mise --version >/dev/null' && dpkg -s build-essential libssl-dev pkg-config >/dev/null
}

check "first install succeeds" dots install1 install --yes $apps
check "SSH creates a passphrase-protected P-521 key" ssh_key
check "second install succeeds" dots install2 install --yes $apps
check "second install shows 0 changed and 0 failed" clean_summary install2
check "status reports everything installed and linked" dots status status $apps
check "status shows the rust version as a number" rust_status_version
check "rustc and cargo run through mise" rust_toolchain
check "pkg-config finds OpenSSL and cc exists" rust_build_deps
check "a crate that links OpenSSL builds" rust_openssl_crate
check "a zsh login shell finds rustc and cargo" rust_zsh_path
check "docker compose and buildx run" docker_plugins
check "deleting rust alone succeeds" dots deleterust delete --yes rust
check "deleting rust removes it from the global mise config" rust_gone
check "deleting rust keeps mise and the shared build tools" mise_and_build_tools_kept
check "first delete succeeds" dots delete1 delete --yes $apps
check "delete takes tester out of the docker group" docker_group_left
check "delete removes Docker's apt source and key" docker_source_gone
check "delete removes libvirt and takes tester out of its group" kvm_libvirt_gone
check "delete keeps QEMU and OVMF" kvm_qemu_kept
check "second delete succeeds" dots delete2 delete --yes $apps
check "second delete shows 0 changed and 0 failed" clean_summary delete2

echo
if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "all checks passed"
