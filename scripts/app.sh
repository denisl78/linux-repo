# To source. load_app <name> reads apps/<name>/app.env into variables, with the defaults, and checks it.
load_app() {
  local dir v
  dir=$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../apps/$1
  unset REPO PACKAGE BINARY ARCHES BUILDS TOOLS DEB_BUILD_DEPS RPM_BUILD_DEPS RPM_REQUIRES RPM_RECOMMENDS RPM_COMMAND
  ARCHES="x64 arm64" BUILDS="deb:ubuntu:22.04" TAG_PREFIX=v
  [ -f "$dir/app.env" ] && [ -f "$dir/build.sh" ] || { echo "apps/$1 needs an app.env and a build.sh" >&2; return 1; }
  . "$dir/app.env" || return 1
  for v in REPO PACKAGE BINARY; do
    [ -n "${!v:-}" ] || { echo "apps/$1/app.env has no $v" >&2; return 1; }
  done
  for v in $ARCHES; do
    [[ $v == x64 || $v == arm64 ]] || { echo "apps/$1/app.env: unknown architecture $v" >&2; return 1; }
  done
  for v in $BUILDS; do
    [[ $v == deb:?* || $v == rpm:?* ]] || { echo "apps/$1/app.env: BUILDS has $v, not deb:<image> or rpm:<image>" >&2; return 1; }
  done
}
