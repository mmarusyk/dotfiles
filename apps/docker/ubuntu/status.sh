# shellcheck shell=bash
# Ubuntu: every package installed and the user in the docker group. Prints the
# Docker version.
dots_next || return 1
_docker_in_group || return 1
_dots_item_version apt:docker-ce
