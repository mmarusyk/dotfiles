#!/usr/bin/env bats
# docker app: Docker's apt repo, Engine with compose and buildx on Ubuntu, and
# the user in the docker group.

setup() {
  load helpers
  setup_dots
  STUB="$BATS_TEST_TMPDIR/bin"
  FAKE="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$STUB" "$FAKE"
  export FAKE
  export DOTS_DETAIL_FILE="$BATS_TEST_TMPDIR/details"
  cp -R "$DOTS_REPO/apps/docker" "$DOTS_ROOT/apps/docker"
  # System paths come from the app file; point them at fake ones.
  sed -e "s|^DOCKER_KEY=.*|DOCKER_KEY=$FAKE/docker.asc|" \
    -e "s|^DOCKER_SOURCE=.*|DOCKER_SOURCE=$FAKE/docker.sources|" \
    -e "s|^DOCKER_OS_RELEASE=.*|DOCKER_OS_RELEASE=$FAKE/os-release|" \
    "$DOTS_REPO/apps/docker.sh" >"$DOTS_ROOT/apps/docker.sh"
  echo "VERSION_CODENAME=resolute" >"$FAKE/os-release"
  printf '#!/bin/sh\necho amd64\n' >"$STUB/dpkg"
  # curl writes a fake key wherever -o points.
  cat >"$STUB/curl" <<'STUBEOF'
#!/bin/sh
while [ $# -gt 0 ]; do
  if [ "$1" = -o ]; then echo KEY >"$2"; fi
  shift
done
STUBEOF
  # Fakes driven by files in $FAKE:
  #   apt-<pkg>    present: the apt package is installed; its content is the version
  #   user-groups  the groups `id -nG tester` lists (absent: only tester)
  cat >"$STUB/dpkg-query" <<'STUBEOF'
#!/bin/sh
for last; do :; done
[ -f "$FAKE/apt-$last" ] || exit 1
case "$*" in
  *Version*) cat "$FAKE/apt-$last" ;;
  *) printf 'install ok installed' ;;
esac
STUBEOF
  real_id=$(command -v id)
  cat >"$STUB/id" <<STUBEOF
#!/bin/sh
case "\$1" in
  -un) echo tester ;;
  -nG) cat "\$FAKE/user-groups" 2>/dev/null || echo tester ;;
  *) exec $real_id "\$@" ;;
esac
STUBEOF
  chmod +x "$STUB/dpkg-query" "$STUB/id" "$STUB/dpkg" "$STUB/curl"
  PATH="$STUB:$PATH"
}

ALL="docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin"

installed() {
  local p
  for p in $ALL; do echo 1.0 >"$FAKE/apt-$p"; done
  echo '5:29.10.2-1~ubuntu.26.04~resolute' >"$FAKE/apt-docker-ce"
  echo "tester sudo docker" >"$FAKE/user-groups"
}

source_file() {
  printf '%s\n' 'Types: deb' 'URIs: https://download.docker.com/linux/ubuntu' \
    'Suites: resolute' 'Components: stable' 'Architectures: amd64' "Signed-By: $FAKE/docker.asc"
}

@test "docker is supported on ubuntu and not on macos" {
  run runner docker _info
  [ "$status" -eq 0 ]
  [[ $output == *"supported=yes"* ]]
  DOTS_OS=macos run runner docker _info
  [ "$status" -eq 0 ]
  [[ $output == *"supported=no"* ]]
}

@test "bootstrap adds Docker's key and apt source" {
  DOTS_DRY_RUN=true run runner docker bootstrap
  [ "$status" -eq 0 ]
  [[ $output == *"$FAKE/docker.asc"* ]]
  [[ $output == *"$FAKE/docker.sources"* ]]
}

@test "bootstrap changes nothing when the key and source match" {
  echo KEY >"$FAKE/docker.asc"
  source_file >"$FAKE/docker.sources"
  DOTS_DRY_RUN=true run runner docker bootstrap
  [ "$status" -eq 0 ]
  [ ! -s "$DOTS_CHANGES_FILE" ]
}

@test "bootstrap fails without an Ubuntu codename" {
  : >"$FAKE/os-release"
  DOTS_DRY_RUN=true run runner docker bootstrap
  [ "$status" -ne 0 ]
  [[ $output == *"no Ubuntu codename"* ]]
}

@test "install adds the packages and puts the user in the docker group" {
  DOTS_DRY_RUN=true run runner docker install
  [ "$status" -eq 0 ]
  [[ $output != *"apt-get remove"* ]]
  [[ $output == *"apt-get install -y $ALL"* ]]
  [[ $output == *"usermod -aG docker tester"* ]]
  [[ $(cat "$DOTS_DETAIL_FILE") == *"log out and back in"* ]]
}

@test "install removes the conflicting packages first" {
  echo 1.0 >"$FAKE/apt-docker.io"
  echo 1.0 >"$FAKE/apt-runc"
  DOTS_DRY_RUN=true run runner docker install
  [ "$status" -eq 0 ]
  [[ $output == *"apt-get remove -y docker.io runc"*"apt-get install -y $ALL"* ]]
}

@test "install changes nothing when everything is in place" {
  installed
  DOTS_DRY_RUN=true run runner docker install
  [ "$status" -eq 0 ]
  [[ $output != *"apt-get"* ]]
  [[ $output != *"usermod"* ]]
  [ ! -s "$DOTS_CHANGES_FILE" ]
}

@test "status prints the docker version when everything is in place" {
  installed
  run runner docker status
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = '5:29.10.2-1~ubuntu.26.04~resolute' ]
}

@test "status fails without compose or without the docker group" {
  installed
  rm "$FAKE/apt-docker-compose-plugin"
  run runner docker status
  [ "$status" -ne 0 ]
  installed
  echo "tester sudo" >"$FAKE/user-groups"
  run runner docker status
  [ "$status" -ne 0 ]
}

@test "delete purges the packages, the source, the key and the group membership" {
  installed
  touch "$FAKE/docker.asc" "$FAKE/docker.sources"
  DOTS_DRY_RUN=true run runner docker delete
  [ "$status" -eq 0 ]
  [[ $output == *"gpasswd -d tester docker"* ]]
  [[ $output == *"apt-get purge -y $ALL"* ]]
  [[ $output == *"rm -f $FAKE/docker.sources"* ]]
  [[ $output == *"rm -f $FAKE/docker.asc"* ]]
  [[ $output != *"/var/lib/docker"* ]]
}
