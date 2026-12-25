# shellcheck shell=bash
# Ubuntu: the latest release's .deb; apt pulls in its dependencies.
orca_latest || return 1
orca_install_deb
