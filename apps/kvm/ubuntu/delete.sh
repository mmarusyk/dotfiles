# shellcheck shell=bash
# Ubuntu: the user out of the libvirt group, then only the libvirt packages.
# QEMU, OVMF, swtpm-tools, cpu-checker, the kvm group and the VM disk images
# in /var/lib/libvirt stay (see KVM_LIBVIRT in apps/kvm.sh).
if _kvm_in_group libvirt; then
  run sudo gpasswd -d "$(id -un)" libvirt
fi
# shellcheck disable=SC2034  # read by dots_default_delete
APT=$KVM_LIBVIRT
dots_next
