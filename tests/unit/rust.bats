#!/usr/bin/env bats
# rust app: the stable toolchain through mise, pkg-config (and openssl@3 on
# macOS) for crates that link C libraries, an update that follows the stable
# channel, and a delete that keeps the shared build tools.

setup() {
  load helpers
  setup_dots
  cp "$DOTS_REPO/apps/rust.sh" "$DOTS_ROOT/apps/rust.sh"
  STUB="$BATS_TEST_TMPDIR/bin"
  FAKE="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$STUB" "$FAKE"
  export FAKE
  # Fakes driven by files in $FAKE; every call is logged to $FAKE/calls.
  #   mise-ls      output of `mise ls --global --installed rust` (absent: none)
  #   rustc        output of `rustc --version` under `mise x`
  #   rustup-check output of `rustup check` under `mise x` (absent: it fails)
  #   apt-<pkg>    present: the apt package is installed
  #   brew-<pkg>   present: the Homebrew formula is installed
  #   brew-outdated output of `brew outdated` (absent: nothing outdated)
  cat >"$STUB/mise" <<'STUBEOF'
#!/bin/sh
echo "mise $*" >>"$FAKE/calls"
dir=$(pwd)
if [ "$1" = -C ]; then dir=$2; shift 2; fi
case "$1" in
  ls) if [ -f "$FAKE/mise-ls" ]; then cat "$FAKE/mise-ls"; fi; exit 0 ;;
  x)
    echo "mise x in $dir" >>"$FAKE/calls"
    shift; [ "$1" = -- ] && shift
    case "$1 $2" in
      rustc*) cat "$FAKE/rustc"; exit 0 ;;
      "rustup check") if [ -f "$FAKE/rustup-check" ]; then cat "$FAKE/rustup-check"; exit 0; fi; exit 1 ;;
      "rustup update") exit 0 ;;
    esac
    exit 1 ;;
esac
exit 0
STUBEOF
  cat >"$STUB/dpkg-query" <<'STUBEOF'
#!/bin/sh
for last; do :; done
if [ -f "$FAKE/apt-$last" ]; then printf 'install ok installed'; exit 0; fi
exit 1
STUBEOF
  cat >"$STUB/brew" <<'STUBEOF'
#!/bin/sh
echo "brew $*" >>"$FAKE/calls"
for last; do :; done
if [ "$1" = list ] && [ -f "$FAKE/brew-$last" ]; then echo "$last 1.0"; exit 0; fi
if [ "$1" = outdated ]; then cat "$FAKE/brew-outdated" 2>/dev/null; exit 0; fi
exit 1
STUBEOF
  chmod +x "$STUB/mise" "$STUB/dpkg-query" "$STUB/brew"
  PATH="$STUB:$PATH"
}

installed() { # rust stable (rustc 1.83.0) as mise lists it, plus pkg-config
  printf 'rust  stable (symlink)  ~/.config/mise/config.toml  stable\n' >"$FAKE/mise-ls"
  echo 'rustc 1.83.0 (90b35a623 2024-11-26)' >"$FAKE/rustc"
  touch "$FAKE/apt-pkg-config" "$FAKE/brew-pkg-config" "$FAKE/brew-openssl@3"
}

calls() { cat "$FAKE/calls" 2>/dev/null || true; }

@test "rust needs mise and is supported on ubuntu and macos" {
  for os in ubuntu macos; do
    DOTS_OS=$os run runner rust _info
    [ "$status" -eq 0 ]
    [[ $output == *"deps=mise"* ]]
    [[ $output == *"supported=yes"* ]]
  done
}

@test "install on ubuntu adds pkg-config, then the stable toolchain" {
  DOTS_DRY_RUN=true run runner rust install
  [ "$status" -eq 0 ]
  [[ $output == *"apt-get install -y pkg-config"* ]]
  [[ $output == *"mise use -g rust@stable"* ]]
  [[ $output != *"libssl-dev"* ]]
  [[ $output != *"build-essential"* ]]
}

@test "install on macos adds pkg-config and openssl@3 from Homebrew" {
  DOTS_OS=macos DOTS_DRY_RUN=true run runner rust install
  [ "$status" -eq 0 ]
  [[ $output == *"brew install pkg-config openssl@3"* ]]
  [[ $output == *"mise use -g rust@stable"* ]]
}

@test "status prints the rust version when everything is installed" {
  installed
  run runner rust status
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = 1.83.0 ]
  DOTS_OS=macos run runner rust status
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = 1.83.0 ]
}

@test "status prints the version mise lists when it is a number" {
  installed
  printf 'rust  1.84.0  ~/.config/mise/config.toml  1.84\n' >"$FAKE/mise-ls"
  run runner rust status
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = 1.84.0 ]
}

@test "status asks rustc for the version when mise lists the channel name" {
  installed
  run runner rust status
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = 1.83.0 ]
}

@test "status fails without the mise toolchain" {
  installed
  rm "$FAKE/mise-ls"
  run runner rust status
  [ "$status" -ne 0 ]
}

@test "status fails without pkg-config" {
  installed
  rm "$FAKE/apt-pkg-config"
  run runner rust status
  [ "$status" -ne 0 ]
  rm "$FAKE/brew-pkg-config"
  DOTS_OS=macos run runner rust status
  [ "$status" -ne 0 ]
}

@test "status fails on macos without openssl@3" {
  installed
  rm "$FAKE/brew-openssl@3"
  DOTS_OS=macos run runner rust status
  [ "$status" -ne 0 ]
}

@test "status asks mise from the home folder, not the current project" {
  installed
  mkdir -p "$BATS_TEST_TMPDIR/project"
  cd "$BATS_TEST_TMPDIR/project"
  run runner rust status
  [ "$status" -eq 0 ]
  [[ $(calls) == *"mise x in $HOME"* ]]
  [[ $(calls) != *"mise x in $BATS_TEST_TMPDIR/project"* ]]
}

@test "update upgrades when rustup reports a newer stable" {
  installed
  printf '%s\n' \
    'stable-x86_64-unknown-linux-gnu - update available: 1.82.0 (f6e511eec 2024-10-15) -> 1.83.0 (90b35a623 2024-11-26)' \
    'rustup - Up to date : 1.27.1' >"$FAKE/rustup-check"
  run runner rust update
  [ "$status" -eq 0 ]
  [[ $(calls) == *"rustup update stable --no-self-update"* ]]
  [ "$(changes)" -eq 1 ]
}

@test "update also accepts the older capitalised Up to date" {
  installed
  echo 'stable-x86_64-unknown-linux-gnu - Up to date : 1.83.0' >"$FAKE/rustup-check"
  run runner rust update
  [ "$status" -eq 0 ]
  [ "$(changes)" -eq 0 ]
}

@test "update changes nothing when the stable toolchain is up to date" {
  installed
  printf '%s\n' \
    'stable-x86_64-unknown-linux-gnu - up to date: 1.83.0 (90b35a623 2024-11-26)' \
    'nightly-x86_64-unknown-linux-gnu - update available: 1.85.0-nightly -> 1.86.0-nightly' \
    'rustup - up to date : 1.29.3' >"$FAKE/rustup-check"
  run runner rust update
  [ "$status" -eq 0 ]
  [[ $(calls) != *"rustup update"* ]]
  [ "$(changes)" -eq 0 ]
}

@test "update warns and changes nothing when rustup check fails" {
  installed
  run runner rust update
  [ "$status" -eq 0 ]
  [[ $output == *"rustup check gave no answer"* ]]
  [[ $(calls) != *"rustup update"* ]]
  [ "$(changes)" -eq 0 ]
}

@test "update still upgrades when rustup reads differently" {
  installed
  echo 'stable-x86_64-unknown-linux-gnu - something new' >"$FAKE/rustup-check"
  run runner rust update
  [ "$status" -eq 0 ]
  [[ $(calls) == *"rustup update stable --no-self-update"* ]]
}

@test "update checks rustup from the home folder, not the current project" {
  installed
  echo 'stable-x86_64-unknown-linux-gnu - up to date: 1.83.0' >"$FAKE/rustup-check"
  mkdir -p "$BATS_TEST_TMPDIR/project"
  cd "$BATS_TEST_TMPDIR/project"
  run runner rust update
  [ "$status" -eq 0 ]
  [[ $(calls) == *"mise x in $HOME"* ]]
  [[ $(calls) != *"mise x in $BATS_TEST_TMPDIR/project"* ]]
}

@test "update also upgrades pkg-config and openssl@3 from Homebrew" {
  installed
  echo 'stable-aarch64-apple-darwin - up to date: 1.83.0' >"$FAKE/rustup-check"
  echo 'openssl@3' >"$FAKE/brew-outdated"
  DOTS_OS=macos DOTS_DRY_RUN=true run runner rust update
  [ "$status" -eq 0 ]
  [[ $output == *"brew upgrade --formula pkg-config openssl@3"* ]]
}

@test "delete removes only the mise toolchain on ubuntu" {
  installed
  DOTS_DRY_RUN=true run runner rust delete
  [ "$status" -eq 0 ]
  [[ $output == *"mise unuse -g --yes --no-prune rust"* ]]
  [[ $output != *"apt-get remove"* ]]
  [[ $output != *"pkg-config"* ]]
}

@test "delete keeps pkg-config and openssl@3 on macos" {
  installed
  DOTS_OS=macos DOTS_DRY_RUN=true run runner rust delete
  [ "$status" -eq 0 ]
  [[ $output == *"mise unuse -g --yes --no-prune rust"* ]]
  [[ $output != *"brew uninstall"* ]]
}

@test "delete changes nothing when the toolchain is already gone" {
  touch "$FAKE/apt-pkg-config"
  run runner rust delete
  [ "$status" -eq 0 ]
  [ "$(changes)" -eq 0 ]
  [[ $(calls) != *"unuse"* ]]
}
