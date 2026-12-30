#!/bin/bash
# Checks that a folder has an app's deb and rpm for each of its architectures, of the release's version, and makes the
# rpms from the debs where the build made none. Then checks that the debs' programs run with Ubuntu 22.04's glibc.
# Usage: check.sh <app, from apps/> <version> <folder>
# Needs rpm, rpmbuild, dpkg-deb and readelf.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
. "$here/app.sh"
load_app "$1"
v=$2 max=2.35
cd "$3"

want_debs= want_rpms=
for arch in $ARCHES; do
  case $arch in
    x64) deb=amd64 rpm=x86_64 ;;
    arm64) deb=arm64 rpm=aarch64 ;;
  esac
  want_debs+="$PACKAGE $v $deb"$'\n' want_rpms+="$PACKAGE $v $rpm"$'\n'
  if ! ls ./*."$rpm".rpm > /dev/null 2>&1; then
    [ -n "${RPM_REQUIRES:-}" ] || { echo "No $rpm rpm, and apps/$1/app.env has no RPM_REQUIRES to make it"; exit 1; }
    for f in *.deb; do
      if [ "$(dpkg-deb -f "$f" Architecture)" = "$deb" ]; then
        bash "$here/deb2rpm.sh" "$f" . "$BINARY" "$RPM_COMMAND" "$RPM_REQUIRES" "${RPM_RECOMMENDS:-}"
      fi
    done
  fi
done

debs=$(for f in *.deb; do dpkg-deb -W --showformat='${Package} ${Version} ${Architecture}\n' "$f"; done | sort)
[ "$debs" = "$(sort <<< "${want_debs%$'\n'}")" ] || { printf 'Expected the debs:\n%sGot:\n%s\n' "$want_debs" "$debs"; exit 1; }
rpms=$(for f in *.rpm; do rpm -qp --nosignature --qf '%{NAME} %{VERSION} %{ARCH}\n' "$f"; done | sort)
[ "$rpms" = "$(sort <<< "${want_rpms%$'\n'}")" ] || { printf 'Expected the rpms:\n%sGot:\n%s\n' "$want_rpms" "$rpms"; exit 1; }

# A program needs at least the glibc it was built with. readelf reads those of other architectures too.
files=$(mktemp -d)
trap 'rm -rf "$files"' EXIT
for f in *.deb; do
  dpkg-deb -x "$f" "$files/$f"
done
find "$files" -type f -print0 | while IFS= read -r -d '' f; do
  # readelf and grep fail on the files that aren't programs, or need no glibc.
  need=$(set +o pipefail; readelf -VW "$f" 2> /dev/null | grep -oE 'GLIBC_[0-9.]+' | sed 's/GLIBC_//' | sort -Vu | tail -1)
  [ -z "$need" ] || printf '%s %s\n' "$need" "${f#"$files"/}"
done | sort -V > "$files/needs"
[ -s "$files/needs" ] || { echo "Found no program that needs glibc"; exit 1; }
tail -3 "$files/needs"
too_new=$(while read -r need f; do if [ "$(printf '%s\n' "$need" "$max" | sort -V | tail -1)" != "$max" ]; then echo "$need $f"; fi; done < "$files/needs")
[ -z "$too_new" ] || { printf '::error::Needs a newer glibc than %s:\n%s\n' "$max" "$too_new"; exit 1; }
ls -l
