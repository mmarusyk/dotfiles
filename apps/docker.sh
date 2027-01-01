#!/usr/bin/env bash
# Docker Engine with the `docker compose` and `docker buildx` plugins, from
# Docker's apt repo, as https://docs.docker.com/engine/install/ubuntu/ and
# https://docs.docker.com/compose/install/linux/ describe. The commands live
# in apps/docker/ubuntu/, so macOS reports the app as unsupported.
# shellcheck disable=SC2034  # app data, read by the engine
APT="docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin"

# The paths the guide uses, so a machine set up by hand has no second source
# for the same repo (apt refuses two different Signed-By values).
DOCKER_KEY="$DOTS_APT_KEYRINGS/docker.asc"
DOCKER_SOURCE="$DOTS_APT_SOURCES/docker.sources"
DOCKER_REPO="https://download.docker.com/linux/ubuntu"
DOCKER_OS_RELEASE=/etc/os-release
# The distribution's own packages, which the guide removes first.
DOCKER_CONFLICTS="docker.io docker-compose docker-compose-v2 docker-doc docker-buildx podman-docker containerd runc"

# _docker_in_group: the user is in the docker group. `id -nG USER` reads the
# group database, so a change shows before the next login.
_docker_in_group() {
  case " $(id -nG "$(id -un)" 2>/dev/null) " in
    *" docker "*) return 0 ;;
  esac
  return 1
}
