# shellcheck shell=bash
# Ubuntu: the user out of the docker group, the packages purged, then the apt
# source and key. Images, containers and volumes in /var/lib/docker and
# /var/lib/containerd stay.
if _docker_in_group; then
  run sudo gpasswd -d "$(id -un)" docker
fi
docker_pkgs=()
for docker_pkg in $APT docker-ce-rootless-extras; do
  if _dots_apt_installed "$docker_pkg"; then docker_pkgs+=("$docker_pkg"); fi
done
if [ "${#docker_pkgs[@]}" -gt 0 ]; then _dots_apt purge -y "${docker_pkgs[@]}"; fi
for docker_file in "$DOCKER_SOURCE" "$DOCKER_KEY"; do
  if [ -e "$docker_file" ]; then run sudo rm -f "$docker_file"; fi
done
