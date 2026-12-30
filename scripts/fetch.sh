#!/bin/bash
# Downloads the .deb and .rpm packages of an app's release, and checks them against the release's checksums: those in
# electron-builder's latest-linux*.yml when the release has them, else the sha256 GitHub records for each file it
# holds. When the release has no rpms, makes them from the debs.
# Usage: fetch.sh <app, from apps/> <tag> <new folder>
# Needs gh, rpm, rpmbuild and dpkg-deb.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
. "$here/../apps/$1.env"
tag=$2 v=${2#v}
mkdir "$3"
cd "$3"
# ASSETS: the files of the release that are this app's, when it holds more than one app's ('*.deb *.rpm' by default).
# ARCHES: the architectures it is built for (amd64 and arm64 by default).
arches=${ARCHES:-amd64 arm64}
patterns=()
for p in ${ASSETS:-*.deb *.rpm}; do patterns+=(-p "$p"); done
gh release download "$tag" -R "$REPO" "${patterns[@]}"
gh release download "$tag" -R "$REPO" -p latest-linux.yml -p latest-linux-arm64.yml 2> /dev/null || true

expected() { for a in $arches; do echo "$PACKAGE $v $(case $1 in rpm) [ "$a" = amd64 ] && echo x86_64 || echo aarch64 ;; *) echo "$a" ;; esac)"; done | sort; }
debs=$(for f in *.deb; do dpkg-deb -W --showformat='${Package} ${Version} ${Architecture}\n' "$f"; done | sort)
[ "$debs" = "$(expected deb)" ] || { echo "Expected the debs of $PACKAGE $v for $arches, got: $debs"; exit 1; }
if ls latest-linux*.yml > /dev/null 2>&1; then
  for f in *.deb *.rpm; do
    [ -e "$f" ] || continue
    # electron-builder's update files: "- url: <file>" then "sha512: <base64>".
    sum=$(awk -v f="$f" '$1 == "-" && $2 == "url:" { u = $3 } $1 == "sha512:" && u == f { print $2; exit }' latest-linux*.yml)
    [ -n "$sum" ] || { echo "No checksum for $f"; exit 1; }
    [ "$(openssl dgst -sha512 -binary "$f" | base64 -w0)" = "$sum" ] || { echo "Wrong checksum for $f"; exit 1; }
    echo "Checked $f"
  done
  rm latest-linux*.yml
else
  # GitHub's own record of each file: "sha256:<hex>", kept when the file was uploaded.
  gh api "repos/$REPO/releases/tags/$tag" --jq '.assets[] | "\(.name) \(.digest // "")"' > digests
  for f in *.deb *.rpm; do
    [ -e "$f" ] || continue
    sum=$(awk -v f="$f" '$1 == f { sub(/^sha256:/, "", $2); print $2; exit }' digests)
    [ -n "$sum" ] || { echo "GitHub has no checksum for $f"; exit 1; }
    [ "$(sha256sum "$f" | cut -d' ' -f1)" = "$sum" ] || { echo "Wrong checksum for $f"; exit 1; }
    echo "Checked $f"
  done
  rm digests
fi

if ! ls *.rpm > /dev/null 2>&1; then
  [ -n "${RPM_REQUIRES:-}" ] || { echo "No rpms, and apps/$1.env has no RPM_REQUIRES to make them"; exit 1; }
  for f in *.deb; do
    bash "$here/deb2rpm.sh" "$f" . "$BINARY" "$RPM_COMMAND" "$RPM_REQUIRES" "${RPM_RECOMMENDS:-}"
  done
fi
rpms=$(for f in *.rpm; do rpm -qp --nosignature --qf '%{NAME} %{VERSION} %{ARCH}\n' "$f"; done | sort)
[ "$rpms" = "$(expected rpm)" ] || { echo "Expected the rpms of $PACKAGE $v for $arches, got: $rpms"; exit 1; }
ls -l
