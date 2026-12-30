#!/bin/bash
# Installs or updates Claude Desktop on Fedora. Anthropic only has a .deb, whose license doesn't let others pass it on, so
# this gets it from Anthropic, checks its signature, and makes the .rpm on this computer. Does nothing when it's up to date.
# Usage: claude-desktop.sh             make the rpm and install it, with sudo dnf
#        claude-desktop.sh <folder>    only make the rpm, into the folder
# Run it as yourself, not as root. Needs rpm-build, binutils, gnupg2 and curl.
set -euo pipefail
base=https://downloads.claude.ai/claude-desktop
# From https://code.claude.com/docs/en/desktop-linux
fingerprint=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE

die() { echo "$*" >&2; exit 1; }
[ "$(id -u)" != 0 ] || [ $# -gt 0 ] || die "Run it as yourself: it asks for sudo when it installs"
missing=
for t in rpmbuild:rpm-build ar:binutils gpg:gnupg2 curl:curl; do
  command -v "${t%%:*}" > /dev/null || missing+=" ${t#*:}"
done
[ -z "$missing" ] || die "First: sudo dnf install$missing"
arch=$(uname -m)
case $arch in
  x86_64) deb_arch=amd64 qemu=qemu-system-x86-core firmware=edk2-ovmf ;;
  aarch64) deb_arch=arm64 qemu=qemu-system-aarch64-core firmware=edk2-aarch64 ;;
  *) die "Claude Desktop isn't made for $arch" ;;
esac

# Not in /tmp, which is in memory on Fedora: this takes about 2 GB.
top=$(mktemp -d /var/tmp/claude-desktop.XXXXXX)
trap 'rm -rf "$top"' EXIT
mkdir -m 700 "$top/gpg"
get() { curl -fsSL --retry 3 --proto '=https' "$base/$1" -o "$2"; }
gpg_() { gpg --homedir "$top/gpg" --batch --quiet --no-autostart "$@"; }

# The key, by its fingerprint; it signs Release, which has the sum of Packages, which has the sum of the deb.
get key.asc "$top/key.asc"
gpg_ --import "$top/key.asc" 2> /dev/null
keys=$(gpg_ --with-colons --list-keys | awk -F: '$1 == "pub" { p = 1 } $1 == "fpr" && p { print $10; p = 0 }')
[ "$keys" = "$fingerprint" ] || die "The key isn't Anthropic's $fingerprint, but: $keys"
# Not InRelease, which has both in one: apt takes its signature, but gpg says it's bad (December 2026).
get apt/stable/dists/stable/Release "$top/Release"
get apt/stable/dists/stable/Release.gpg "$top/Release.gpg"
gpg_ --verify "$top/Release.gpg" "$top/Release" 2> "$top/gpg.log" || { cat "$top/gpg.log" >&2; die "The signature is wrong"; }
until=$(sed -n 's/^Valid-Until: //p' "$top/Release")
[ -z "$until" ] || [ "$(date -d "$until" +%s)" -gt "$(date +%s)" ] || die "The package list is out of date, since $until"
list=main/binary-$deb_arch/Packages
sum=$(awk -v f="$list" '/^[^ ]/ { s = $1 == "SHA256:" } s && $3 == f { print $1 }' "$top/Release")
get "apt/stable/dists/stable/$list" "$top/Packages"
[ -n "$sum" ] && echo "$sum  $top/Packages" | sha256sum --check --quiet || die "The package list isn't the signed one"

read -r version file sum < <(awk -v RS= -F'\n' '{
  delete v
  for (i = 1; i <= NF; i++) if (match($i, /^[A-Za-z0-9-]+: /)) v[substr($i, 1, RLENGTH - 2)] = substr($i, RLENGTH + 1)
  if (v["Package"] == "claude-desktop") print v["Version"], v["Filename"], v["SHA256"]
}' "$top/Packages" | sort -V | tail -1)
[[ $version =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "Unexpected version: $version"
installed=$(rpm -q --qf '%{VERSION}' claude-desktop 2> /dev/null) || installed=
if [ $# = 0 ] && [ "$installed" = "$version" ]; then echo "Claude Desktop $version is installed already"; exit 0; fi

echo "Getting Claude Desktop $version${installed:+, to replace $installed}"
get "apt/stable/$file" "$top/deb"
echo "$sum  $top/deb" | sha256sum --check --quiet || die "The package isn't the signed one"
mkdir "$top/root"
data=$(ar t "$top/deb" | grep '^data\.tar')
ar p "$top/deb" "$data" > "$top/data"
tar -xf "$top/data" -C "$top/root" --no-same-owner
rm "$top/deb" "$top/data"
rm -r "$top/root/usr/share/lintian"

# What the deb's install script does that applies to Fedora, as files of the package. The rest sets up apt and AppArmor.
app=$top/root/usr/lib/claude-desktop
[ -x "$app/claude-desktop" ] || die "The package isn't laid out as before: no /usr/lib/claude-desktop/claude-desktop"
copy() { if [ -f "$app/resources/$1" ]; then install -Dm644 "$app/resources/$1" "$top/root/usr/share/$2/${1##*/}"; fi; }
copy gnome-search-provider/com.anthropic.Claude.search-provider.ini gnome-shell/search-providers
copy gnome-search-provider/com.anthropic.Claude.SearchProvider.service dbus-1/services
copy linux-mime/com.anthropic.Claude.xml mime/packages
if [ -x "$app/resources/bin/ccd" ]; then ln -s ../lib/claude-desktop/resources/bin/ccd "$top/root/usr/bin/ccd"; fi

# rpm finds the libraries the programs link to; the Requires are the ones they load later. The Recommends are for Cowork,
# the tray icon and the keyring.
cat > "$top/spec" <<SPEC
Name: claude-desktop
Version: $version
Release: 1.local
Summary: Desktop application for Claude.ai
License: Proprietary
URL: https://claude.ai
Requires: gtk3, libnotify, libsecret, nss, xdg-utils, xdg-desktop-portal
Recommends: $qemu, $firmware, virtiofsd, bubblewrap, socat, openssh-clients
Recommends: libayatana-appindicator-gtk3, gnome-keyring, xdg-desktop-portal-gtk
%global __provides_exclude_from ^/usr/lib/claude-desktop/.*$
%global __requires_exclude ^lib(ffmpeg|vulkan|vk_swiftshader)\\\\.so
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none
%global _binary_payload w3.zstdio

%description
Claude Desktop, made on this computer from Anthropic's .deb.

%install
mkdir -p %{buildroot}
mv "$top/root/usr" %{buildroot}/

%files
%defattr(-,root,root)
$(cd "$top/root"
  find usr/lib/claude-desktop usr/share/doc/claude-desktop -type d -printf '%%dir "/%p"\n'
  find usr \( -type f -o -type l \) ! -name chrome-sandbox -printf '"/%p"\n')
%attr(4755,root,root) "/usr/lib/claude-desktop/chrome-sandbox"
SPEC
echo "Making the rpm"
rpmbuild --quiet -bb --define "_topdir $top/build" --define "_rpmdir $top/rpm" "$top/spec" > "$top/log" 2>&1 ||
  { cat "$top/log" >&2; die "rpmbuild failed"; }
rpm=$(find "$top/rpm" -name '*.rpm')

if [ $# -gt 0 ]; then
  mkdir -p "$1"
  cp "$rpm" "$1/"
  echo "Made $1/${rpm##*/}"
else
  chmod 755 "$top"   # dnf may read it as another user
  sudo dnf install -y "$rpm"
fi
