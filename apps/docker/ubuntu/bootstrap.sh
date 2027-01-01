# shellcheck shell=bash
# Ubuntu: Docker's signing key and deb822 apt source. The engine runs
# apt-get update afterwards if either one changed.
# shellcheck source=/dev/null
docker_suite=$(. "$DOCKER_OS_RELEASE" && echo "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}")
if [ -z "$docker_suite" ]; then
  log_error "no Ubuntu codename in $DOCKER_OS_RELEASE"
  return 1
fi
docker_tmp=$(mktemp -d "${TMPDIR:-/tmp}/dots-docker.XXXXXX")
if ! _dots_download "$DOCKER_REPO/gpg" "$docker_tmp/docker.asc"; then
  rm -rf "$docker_tmp"
  log_error "apt key download failed: $DOCKER_REPO/gpg"
  return 1
fi
cat >"$docker_tmp/docker.sources" <<SOURCES
Types: deb
URIs: $DOCKER_REPO
Suites: $docker_suite
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: $DOCKER_KEY
SOURCES
if _dots_install_root_file "$docker_tmp/docker.asc" "$DOCKER_KEY"; then
  _dots_mark_apt_changed
  dots_detail "apt key added"
fi
if _dots_install_root_file "$docker_tmp/docker.sources" "$DOCKER_SOURCE"; then
  _dots_mark_apt_changed
  dots_detail "apt source added"
fi
rm -rf "$docker_tmp"
