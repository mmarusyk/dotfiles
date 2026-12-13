#!/usr/bin/env bash
# KVM virtual machines on Ubuntu (x86_64 only): QEMU, libvirt and virt-manager,
# plus OVMF (UEFI firmware for guests), swtpm-tools (a TPM for guests such as
# Windows 11) and cpu-checker (kvm-ok). Install adds the user to the libvirt
# group, and to kvm when that group exists; both apply after the next login.
# Install warns when /dev/kvm is missing: virtualization is then off in the
# firmware, and VMs run without acceleration. The commands live in
# apps/kvm/ubuntu/, so macOS reports the app as unsupported.
# shellcheck disable=SC2034  # app data, read by the engine
APT="qemu-system-x86 qemu-utils ovmf swtpm-tools libvirt-daemon-system libvirt-clients virtinst virt-manager cpu-checker"

KVM_DEVICE=/dev/kvm
# What delete removes. QEMU, OVMF, swtpm-tools and cpu-checker stay: other
# software (Claude Desktop, GNOME Boxes) depends on them, and `apt-get remove
# -y` would remove that software too.
KVM_LIBVIRT="libvirt-daemon-system libvirt-clients virtinst virt-manager"

# _kvm_in_group GROUP: the user is a member. `id -nG USER` reads the group
# database, so a change shows before the next login.
_kvm_in_group() {
  case " $(id -nG "$(id -un)" 2>/dev/null) " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}
