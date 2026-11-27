# shellcheck shell=bash
# Ubuntu: Chrome is not in the Ubuntu archive, so fetch the current .deb from
# Google's repo, check it against the SHA256 in the repo's Packages index,
# and install it with apt (which pulls in its dependencies).
if [ "$DOTS_ARCH" != x86_64 ]; then
  log_error "Google Chrome has no Linux build for $DOTS_ARCH"
  return 1
fi
chrome_index=$(curl -fsSL "$CHROME_REPO/dists/stable/main/binary-amd64/Packages") || {
  log_error "cannot read $CHROME_REPO"
  return 1
}
chrome_entry=$(printf '%s\n' "$chrome_index" |
  awk '/^Package: google-chrome-stable$/ {p = 1} p && /^(Filename|SHA256):/ {print $2} p && /^$/ {exit}')
chrome_file=$(printf '%s\n' "$chrome_entry" | sed -n 1p)
chrome_sha=$(printf '%s\n' "$chrome_entry" | sed -n 2p)
if [ -z "$chrome_file" ] || [ -z "$chrome_sha" ]; then
  log_error "google-chrome-stable not found in Google's Packages index"
  return 1
fi
chrome_tmp=$(mktemp -d "${TMPDIR:-/tmp}/dots-chrome.XXXXXX")
chmod 755 "$chrome_tmp" # apt reads the file as its own sandbox user
dots_fetch "$CHROME_REPO/$chrome_file" "$chrome_tmp/${chrome_file##*/}" "$chrome_sha" || {
  rm -rf "$chrome_tmp"
  return 1
}
run chmod 644 "$chrome_tmp/${chrome_file##*/}"
_dots_apt install -y "$chrome_tmp/${chrome_file##*/}"
rm -rf "$chrome_tmp"
