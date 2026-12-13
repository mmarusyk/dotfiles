# shellcheck shell=bash
# Ubuntu: the packages, then the user in the libvirt and kvm groups.
# libvirt-daemon-system creates the libvirt group; kvm comes from udev.
if [ "${DOTS_ARCH:-}" != x86_64 ]; then
  log_error "kvm supports x86_64 only, not ${DOTS_ARCH:-unknown}"
  return 1
fi
dots_next
if [ ! -e "$KVM_DEVICE" ]; then
  log_warn "kvm: no $KVM_DEVICE; hardware virtualization is off in the firmware (BIOS/UEFI), so VMs run slowly"
  dots_detail "no $KVM_DEVICE: turn on virtualization in the BIOS/UEFI"
fi
kvm_groups=''
if ! _kvm_in_group libvirt; then kvm_groups=libvirt; fi
if getent group kvm >/dev/null && ! _kvm_in_group kvm; then kvm_groups=${kvm_groups:+$kvm_groups,}kvm; fi
if [ -n "$kvm_groups" ]; then
  run sudo usermod -aG "$kvm_groups" "$(id -un)"
  dots_detail "added to $kvm_groups; log out and back in"
fi
