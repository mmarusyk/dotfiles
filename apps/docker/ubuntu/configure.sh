# shellcheck shell=bash
# Ubuntu: let you run docker without sudo. Membership is root-equivalent and
# takes effect at your next login.
dots_next
if ! getent group docker >/dev/null; then
  if [ "$DOTS_DRY_RUN" = true ]; then
    _dots_log info "[dry-run] would add $(id -un) to the docker group"
    return 0
  fi
  log_error "the docker group does not exist; is docker.io installed?"
  return 1
fi
case " $(id -nG "$(id -un)") " in
  *" docker "*) ;;
  *)
    run sudo usermod -aG docker "$(id -un)"
    dots_detail "added to the docker group; log out and back in"
    ;;
esac
