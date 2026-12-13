#!/usr/bin/env bats
# kvm app: QEMU, libvirt and virt-manager on Ubuntu (x86_64), the user in the
# libvirt and kvm groups, a warning when the firmware has virtualization off,
# and a delete that keeps QEMU for the other software that uses it.

setup() {
  load helpers
  setup_dots
  STUB="$BATS_TEST_TMPDIR/bin"
  FAKE="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$STUB" "$FAKE"
  export FAKE DOTS_ARCH=x86_64
  export DOTS_DETAIL_FILE="$BATS_TEST_TMPDIR/details"
  # The device path comes from the app file; point it at a fake one.
  cp -R "$DOTS_REPO/apps/kvm" "$DOTS_ROOT/apps/kvm"
  sed "s|^KVM_DEVICE=.*|KVM_DEVICE=$FAKE/kvm|" "$DOTS_REPO/apps/kvm.sh" >"$DOTS_ROOT/apps/kvm.sh"
  touch "$FAKE/kvm"
  # Fakes driven by files in $FAKE:
  #   apt-<pkg>     present: the apt package is installed; its content is the version
  #   group-<name>  present: the group exists
  #   user-groups   the groups `id -nG tester` lists (absent: only tester)
  cat >"$STUB/dpkg-query" <<'STUBEOF'
#!/bin/sh
for last; do :; done
[ -f "$FAKE/apt-$last" ] || exit 1
case "$*" in
  *Version*) cat "$FAKE/apt-$last" ;;
  *) printf 'install ok installed' ;;
esac
STUBEOF
  real_id=$(command -v id)
  cat >"$STUB/id" <<STUBEOF
#!/bin/sh
case "\$1" in
  -un) echo tester ;;
  -nG) cat "\$FAKE/user-groups" 2>/dev/null || echo tester ;;
  *) exec $real_id "\$@" ;;
esac
STUBEOF
  cat >"$STUB/getent" <<'STUBEOF'
#!/bin/sh
[ "$1" = group ] && [ -f "$FAKE/group-$2" ] && echo "$2:x:100:"
STUBEOF
  chmod +x "$STUB/dpkg-query" "$STUB/id" "$STUB/getent"
  PATH="$STUB:$PATH"
}

ALL="qemu-system-x86 qemu-utils ovmf swtpm-tools libvirt-daemon-system libvirt-clients virtinst virt-manager cpu-checker"
LIBVIRT="libvirt-daemon-system libvirt-clients virtinst virt-manager"

installed() { # every package, both groups, the user in both
  local p
  for p in $ALL; do echo 1.0 >"$FAKE/apt-$p"; done
  echo 12.0.0-1ubuntu5.7 >"$FAKE/apt-libvirt-daemon-system"
  touch "$FAKE/group-libvirt" "$FAKE/group-kvm"
  echo "tester sudo libvirt kvm" >"$FAKE/user-groups"
}

details() { cat "$DOTS_DETAIL_FILE" 2>/dev/null || true; }

# --- install -----------------------------------------------------------------

@test "kvm is supported on ubuntu and not on macos" {
  run runner kvm _info
  [ "$status" -eq 0 ]
  [[ $output == *"supported=yes"* ]]
  DOTS_OS=macos run runner kvm _info
  [ "$status" -eq 0 ]
  [[ $output == *"supported=no"* ]]
}

@test "install on ubuntu installs QEMU, libvirt and virt-manager" {
  touch "$FAKE/group-kvm"
  DOTS_DRY_RUN=true run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output == *"apt-get install -y $ALL"* ]]
}

@test "install adds only the packages that are missing" {
  for p in qemu-system-x86 qemu-utils ovmf cpu-checker; do touch "$FAKE/apt-$p"; done
  DOTS_DRY_RUN=true run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output == *"apt-get install -y swtpm-tools $LIBVIRT"* ]]
}

@test "install adds the user to the libvirt and kvm groups" {
  touch "$FAKE/group-kvm"
  echo "tester sudo" >"$FAKE/user-groups"
  DOTS_DRY_RUN=true run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output == *"usermod -aG libvirt,kvm tester"* ]]
  [[ $(details) == *"log out and back in"* ]]
}

@test "install adds only libvirt when there is no kvm group" {
  DOTS_DRY_RUN=true run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output == *"usermod -aG libvirt tester"* ]]
  [[ $output != *"libvirt,kvm"* ]]
}

@test "install changes nothing when everything is in place" {
  installed
  DOTS_DRY_RUN=true run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output != *"apt-get"* ]]
  [[ $output != *"usermod"* ]]
  [ ! -s "$DOTS_CHANGES_FILE" ]
}

@test "install warns when the firmware has virtualization off" {
  installed
  rm "$FAKE/kvm"
  run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output == *"hardware virtualization is off in the firmware (BIOS/UEFI)"* ]]
  [[ $(details) == *"BIOS/UEFI"* ]]
}

@test "install does not warn when the kvm device exists" {
  installed
  run runner kvm install
  [ "$status" -eq 0 ]
  [[ $output != *"BIOS/UEFI"* ]]
}

@test "install fails on a CPU other than x86_64" {
  DOTS_ARCH=aarch64 DOTS_DRY_RUN=true run runner kvm install
  [ "$status" -ne 0 ]
  [[ $output == *"kvm supports x86_64 only"* ]]
  [[ $output != *"apt-get"* ]]
}

# --- status ------------------------------------------------------------------

@test "status prints the libvirt version when everything is in place" {
  installed
  run runner kvm status
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = 12.0.0-1ubuntu5.7 ]
}

@test "status fails when one package is missing" {
  installed
  rm "$FAKE/apt-virt-manager"
  run runner kvm status
  [ "$status" -ne 0 ]
}

@test "status fails when the user is not in the libvirt group" {
  installed
  echo "tester sudo kvm" >"$FAKE/user-groups"
  run runner kvm status
  [ "$status" -ne 0 ]
}

# --- delete ------------------------------------------------------------------

@test "delete removes only the libvirt packages and keeps QEMU" {
  installed
  DOTS_DRY_RUN=true run runner kvm delete
  [ "$status" -eq 0 ]
  remove=$(printf '%s\n' "$output" | grep 'apt-get remove -y')
  [ "$(printf '%s\n' "$remove" | wc -l)" -eq 1 ]
  for p in $LIBVIRT; do [[ $remove == *" $p"* ]]; done
  [[ $output != *"qemu"* ]]
  [[ $output != *"ovmf"* ]]
  [[ $output != *"swtpm-tools"* ]]
  [[ $output != *"cpu-checker"* ]]
}

@test "delete removes the user from the libvirt group and keeps kvm" {
  installed
  DOTS_DRY_RUN=true run runner kvm delete
  [ "$status" -eq 0 ]
  [[ $output == *"gpasswd -d tester libvirt"* ]]
  [[ $output != *"gpasswd -d tester kvm"* ]]
}

@test "a second delete changes nothing" {
  for p in qemu-system-x86 qemu-utils ovmf swtpm-tools cpu-checker; do touch "$FAKE/apt-$p"; done
  touch "$FAKE/group-libvirt" "$FAKE/group-kvm"
  echo "tester sudo kvm" >"$FAKE/user-groups"
  DOTS_DRY_RUN=true run runner kvm delete
  [ "$status" -eq 0 ]
  [[ $output != *"apt-get"* ]]
  [[ $output != *"gpasswd"* ]]
  [ ! -s "$DOTS_CHANGES_FILE" ]
}
