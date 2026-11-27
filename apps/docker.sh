#!/usr/bin/env bash
# Docker Engine, CLI, Compose and Buildx, all open source (no Docker Desktop).
# Ubuntu: Ubuntu's own packages; configure adds you to the docker group.
# macOS: Colima runs the engine in a Linux VM; apps/docker/macos/*.sh link the
# Compose and Buildx plugins and run Colima as a login service.
# shellcheck disable=SC2034  # app data, read by the engine
APT="docker.io docker-compose-v2 docker-buildx"
BREW="colima docker docker-compose docker-buildx"

DOCKER_PLUGINS="docker-compose docker-buildx"
DOCKER_PLUGIN_DIR="$HOME/.docker/cli-plugins"
