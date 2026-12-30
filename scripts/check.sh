#!/bin/bash
# Checks that a folder has an app's deb and rpm for each of its architectures, of the release's version, and makes the
# rpms from the debs where the build made none.
# Usage: check.sh <app, from apps/> <tag> <folder>
# Needs rpm, rpmbuild and dpkg-deb.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
. "$here/../apps/$1.env"
v=${2#v}
cd "$3"

want_debs= want_rpms=
for arch in $ARCHES; do
  case $arch in
    x64) deb=amd64 rpm=x86_64 ;;
    arm64) deb=arm64 rpm=aarch64 ;;
    *) echo "Unknown architecture $arch in apps/$1.env"; exit 1 ;;
  esac
  want_debs+="$PACKAGE $v $deb"$'\n' want_rpms+="$PACKAGE $v $rpm"$'\n'
  if ! ls ./*."$rpm".rpm > /dev/null 2>&1; then
    [ -n "${RPM_REQUIRES:-}" ] || { echo "No $rpm rpm, and apps/$1.env has no RPM_REQUIRES to make it"; exit 1; }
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
ls -l
