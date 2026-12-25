#!/usr/bin/env bats
# orca app on Ubuntu: the latest release's .deb, checked against the SHA-512 in
# the release manifest, and reinstalled only when a newer version is out.

setup() {
  load helpers
  setup_dots
  STUB="$BATS_TEST_TMPDIR/bin"
  FAKE="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$STUB" "$FAKE"
  export FAKE DOTS_ARCH=x86_64 TMPDIR="$BATS_TEST_TMPDIR"
  cp -R "$DOTS_REPO/apps/orca" "$DOTS_REPO/apps/orca.sh" "$DOTS_ROOT/apps/"
  # $FAKE/deb is the download, $FAKE/manifest the release manifest and
  # $FAKE/installed the installed version.
  echo "deb content" >"$FAKE/deb"
  manifest "$(base64_sha512 "$FAKE/deb")"
  cat >"$STUB/curl" <<'STUBEOF'
#!/bin/sh
out=''
url=''
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=$2; shift ;;
    http*) url=$1 ;;
  esac
  shift
done
case $url in
  *.yml) cat "$FAKE/manifest" ;;
  *) cp "$FAKE/deb" "$out" ;;
esac
STUBEOF
  cat >"$STUB/dpkg-query" <<'STUBEOF'
#!/bin/sh
[ -f "$FAKE/installed" ] || exit 1
cat "$FAKE/installed"
STUBEOF
  cat >"$STUB/dpkg" <<'STUBEOF'
#!/bin/sh
# --compare-versions A lt B
[ "$2" != "$4" ] && [ "$(printf '%s\n%s\n' "$2" "$4" | sort -V | head -n 1)" = "$2" ]
STUBEOF
  cat >"$STUB/sudo" <<'STUBEOF'
#!/bin/sh
echo "$@" >>"$FAKE/sudo"
STUBEOF
  chmod +x "$STUB/curl" "$STUB/dpkg-query" "$STUB/dpkg" "$STUB/sudo"
  PATH="$STUB:$PATH"
}

# base64 of the file's binary SHA-512, without tools the test images may lack.
base64_sha512() {
  local hex out='' i
  hex=$(sha512sum "$1" | cut -d' ' -f1)
  for ((i = 0; i < ${#hex}; i += 2)); do out+="\\x${hex:i:2}"; done
  printf '%b' "$out" | base64 | tr -d '\n'
}

manifest() { # SHA512 of the amd64 .deb
  cat >"$FAKE/manifest" <<YML
version: 1.5.0
files:
  - url: orca-linux.AppImage
    sha512: other
  - url: orca-ide_1.5.0_amd64.deb
    sha512: $1
  - url: orca-ide-1.5.0.x86_64.rpm
    sha512: other
path: orca-linux.AppImage
sha512: other
YML
}

installs() { cat "$FAKE/sudo" 2>/dev/null || true; }

@test "install on ubuntu installs the checked .deb with apt" {
  run runner orca install
  [ "$status" -eq 0 ]
  [[ $(installs) == *"apt-get install -y "*"/orca-ide_1.5.0_amd64.deb"* ]]
}

@test "install stops on a checksum mismatch" {
  echo "tampered" >"$FAKE/deb"
  run runner orca install
  [ "$status" -ne 0 ]
  [[ $output == *"checksum mismatch"* ]]
  [ -z "$(installs)" ]
}

@test "install fails when the manifest has no .deb for this machine" {
  DOTS_ARCH=aarch64 run runner orca install
  [ "$status" -ne 0 ]
  [[ $output == *"orca-ide_1.5.0_arm64.deb not found"* ]]
  [ -z "$(installs)" ]
}

@test "update installs a newer release" {
  echo 1.4.0 >"$FAKE/installed"
  run runner orca update
  [ "$status" -eq 0 ]
  [[ $(installs) == *"orca-ide_1.5.0_amd64.deb"* ]]
}

@test "update leaves the latest or a newer version alone" {
  for v in 1.5.0 1.6.0; do
    echo "$v" >"$FAKE/installed"
    run runner orca update
    [ "$status" -eq 0 ]
    [ -z "$(installs)" ]
  done
}
