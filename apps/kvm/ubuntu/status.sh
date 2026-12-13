# shellcheck shell=bash
# Ubuntu: every package installed and the user in the libvirt group. Prints
# the libvirt version.
dots_next || return 1
_kvm_in_group libvirt || return 1
_dots_item_version apt:libvirt-daemon-system
