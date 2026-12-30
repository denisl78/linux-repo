#!/bin/bash
# Makes an .rpm out of an electron-builder .deb: the same files, the dependencies by Fedora's names, and the deb's install
# steps that apply to Fedora. The rpm isn't signed.
# Usage: deb2rpm.sh <deb> <folder for the rpm> <program> <command to link to it> <Requires> [<Recommends>]
# Needs dpkg-deb and rpmbuild.
set -euo pipefail
deb=$(realpath "$1") out=$(realpath "$2") program=$3 command=$4 requires=$5 recommends=${6:-}
field() { dpkg-deb -f "$deb" "$1"; }
name=$(field Package) version=$(field Version)
case $(field Architecture) in
  amd64) arch=x86_64 ;;
  arm64) arch=aarch64 ;;
  *) echo "Unexpected architecture: $(field Architecture)"; exit 1 ;;
esac
[[ $version =~ ^[0-9][0-9A-Za-z.+~]*$ ]] || { echo "Version $version doesn't suit rpm"; exit 1; }

top=$(mktemp -d)
mkdir "$top/root"
dpkg-deb -x "$deb" "$top/root"
[ -x "$top/root$program" ] || { echo "$program isn't in $deb"; exit 1; }
sandbox=$(cd "$top/root" && find opt -name chrome-sandbox -printf '/%p\n' | head -1)

# The files, and the folders only this package has: its own under /opt, and its doc folder.
files=$(
  cd "$top/root"
  find opt -mindepth 1 -type d -printf '%%dir "/%p"\n'
  find usr/share/doc -mindepth 1 -maxdepth 1 -type d -printf '%%dir "/%p"\n' 2> /dev/null || true
  find . -mindepth 1 \( -type f -o -type l \) -printf '"/%P"\n'
  echo "\"$command\""
)

cat > "$top/spec" <<SPEC
Name: $name
Version: $version
Release: 1
Summary: $(field Description | head -1)
License: $(field License 2> /dev/null || echo Unknown)
URL: $(field Homepage)
AutoReqProv: no
Requires: $requires
${recommends:+Recommends: $recommends}
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none
%global _binary_payload w6.zstdio

%description
$(field Description | tail -n +2 | sed 's/^ *//; s/^\.$//')

%install
cp -a "$top/root/." %{buildroot}/
mkdir -p "%{buildroot}$(dirname "$command")"
ln -s "$program" "%{buildroot}$command"

%post
# As the deb does: the setuid sandbox only where user namespaces don't work.
${sandbox:+if [ -L /proc/self/ns/user ] && unshare --user true 2> /dev/null; then chmod 0755 '$sandbox'; else chmod 4755 '$sandbox'; fi || true}
update-desktop-database /usr/share/applications > /dev/null 2>&1 || true

%postun
update-desktop-database /usr/share/applications > /dev/null 2>&1 || true

%files
$files
SPEC
rpmbuild --quiet -bb --target "$arch" --define "_topdir $top" --define "_rpmdir $out" \
  --define '_build_name_fmt %%{NAME}-%%{VERSION}-%%{RELEASE}.%%{ARCH}.rpm' "$top/spec"
rm -rf "$top"
