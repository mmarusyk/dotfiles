# shellcheck shell=bash
# Ubuntu: leave the docker group, then uninstall the packages. Images and
# volumes in /var/lib/docker are kept.
case " $(id -nG "$(id -un)") " in
  *" docker "*) run sudo gpasswd -d "$(id -un)" docker ;;
esac
dots_next
