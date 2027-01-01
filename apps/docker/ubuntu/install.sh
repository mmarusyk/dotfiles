# shellcheck shell=bash
# Ubuntu: the conflicting packages out, Docker's packages in, then the user in
# the docker group (docker-ce creates it).
docker_old=()
for docker_pkg in $DOCKER_CONFLICTS; do
  if _dots_apt_installed "$docker_pkg"; then docker_old+=("$docker_pkg"); fi
done
if [ "${#docker_old[@]}" -gt 0 ]; then
  _dots_apt remove -y "${docker_old[@]}"
  dots_detail "removed ${docker_old[*]}"
fi
dots_next
if ! _docker_in_group; then
  run sudo usermod -aG docker "$(id -un)"
  dots_detail "added to docker; log out and back in"
fi
