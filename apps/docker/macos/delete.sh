# shellcheck shell=bash
# macOS: stop Colima, offer to remove its VM (images and volumes go with it),
# unlink the plugins, then uninstall the packages.
if has colima; then
  state=$(brew services list | awk '$1 == "colima" {print $2}')
  if [ -n "$state" ] && [ "$state" != none ]; then run brew services stop colima; fi
  if [ -n "$(colima list 2>/dev/null | awk 'NR > 1')" ] &&
    confirm "remove the colima VM with its images and volumes?"; then
    run colima delete --force
    dots_detail "VM removed"
  fi
fi
for p in $DOCKER_PLUGINS; do
  case $(readlink "$DOCKER_PLUGIN_DIR/$p" 2>/dev/null) in
    */opt/"$p"/bin/"$p") run rm -f "$DOCKER_PLUGIN_DIR/$p" ;;
  esac
done
dots_next
