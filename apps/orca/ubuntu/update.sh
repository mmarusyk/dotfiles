# shellcheck shell=bash
# Ubuntu: install the latest .deb when it is newer. The package adds no apt
# source, and Orca may have updated itself since the last run.
orca_latest || return 1
if dpkg --compare-versions "$(dpkg-query -W -f='${Version}' orca-ide)" lt "$ORCA_VERSION"; then
  orca_install_deb
fi
