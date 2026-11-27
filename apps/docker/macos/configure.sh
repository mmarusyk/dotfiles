# shellcheck shell=bash
# macOS: link Homebrew's Compose and Buildx where the docker CLI finds
# plugins, and run Colima now and at every login.
dots_next
if ! has colima; then
  if [ "$DOTS_DRY_RUN" = true ]; then
    _dots_log info "[dry-run] would link the docker plugins and start colima"
    return 0
  fi
  log_error "the colima command is not on PATH"
  return 1
fi
for p in $DOCKER_PLUGINS; do
  src="$(brew --prefix)/opt/$p/bin/$p"
  if [ "$(readlink "$DOCKER_PLUGIN_DIR/$p" 2>/dev/null)" != "$src" ]; then
    run mkdir -p "$DOCKER_PLUGIN_DIR"
    run ln -sfn "$src" "$DOCKER_PLUGIN_DIR/$p"
    dots_detail "$p plugin linked"
  fi
done
state=$(brew services list | awk '$1 == "colima" {print $2}')
if [ "$state" != started ]; then
  run brew services start colima
  dots_detail "colima started"
fi
