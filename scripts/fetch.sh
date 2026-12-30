#!/bin/bash
# Downloads the .deb and .rpm packages of an app's release, and checks them against the release's checksums. When the
# release has no rpms, makes them from the debs.
# Usage: fetch.sh <app, from apps/> <tag> <new folder>
# Needs gh, rpm, rpmbuild and dpkg-deb.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
. "$here/../apps/$1.env"
tag=$2 v=${2#v}
mkdir "$3"
cd "$3"
gh release download "$tag" -R "$REPO" -p latest-linux.yml -p latest-linux-arm64.yml -p '*.deb' -p '*.rpm'

debs=$(for f in *.deb; do dpkg-deb -W --showformat='${Package} ${Version} ${Architecture}\n' "$f"; done | sort)
[ "$debs" = "$(printf '%s\n' "$PACKAGE $v amd64" "$PACKAGE $v arm64")" ] || { echo "Expected the amd64 and arm64 debs of $PACKAGE $v, got: $debs"; exit 1; }
for f in *.deb *.rpm; do
  [ -e "$f" ] || continue
  # electron-builder's update files: "- url: <file>" then "sha512: <base64>".
  sum=$(awk -v f="$f" '$1 == "-" && $2 == "url:" { u = $3 } $1 == "sha512:" && u == f { print $2; exit }' latest-linux*.yml)
  [ -n "$sum" ] || { echo "No checksum for $f"; exit 1; }
  [ "$(openssl dgst -sha512 -binary "$f" | base64 -w0)" = "$sum" ] || { echo "Wrong checksum for $f"; exit 1; }
  echo "Checked $f"
done
rm latest-linux*.yml

if ! ls *.rpm > /dev/null 2>&1; then
  [ -n "${RPM_REQUIRES:-}" ] || { echo "No rpms, and apps/$1.env has no RPM_REQUIRES to make them"; exit 1; }
  for f in *.deb; do
    bash "$here/deb2rpm.sh" "$f" . "$BINARY" "$RPM_COMMAND" "$RPM_REQUIRES" "${RPM_RECOMMENDS:-}"
  done
fi
rpms=$(for f in *.rpm; do rpm -qp --nosignature --qf '%{NAME} %{VERSION} %{ARCH}\n' "$f"; done | sort)
[ "$rpms" = "$(printf '%s\n' "$PACKAGE $v aarch64" "$PACKAGE $v x86_64")" ] || { echo "Expected the aarch64 and x86_64 rpms of $PACKAGE $v, got: $rpms"; exit 1; }
ls -l
