#!/bin/bash
# What scripts/build.sh runs in the container, as root: installs the tools the app's app.env names, gets the release's
# source, and runs the app's build.sh in it. Leaves the packages in /out.
# Usage: build-inside.sh <app> <tag> <deb or rpm>
set -euo pipefail
. /repo/scripts/app.sh
load_app "$1"
export TAG=$2 KIND=$3 OUT=/out
export VERSION=${TAG#"$TAG_PREFIX"}
case $(uname -m) in
  x86_64) export ARCH=x64 ;;
  aarch64) export ARCH=arm64 ;;
  *) echo "Unknown architecture $(uname -m)"; exit 1 ;;
esac

# shellcheck disable=SC2086
if command -v dnf > /dev/null; then
  dnf install -y --setopt=install_weak_deps=False ca-certificates curl file findutils gcc gcc-c++ git make pkgconf \
    python3 tar xz ${RPM_BUILD_DEPS:-}
else
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  apt-get install -yq --no-install-recommends build-essential ca-certificates curl file git pkg-config python3 xz-utils \
    ${DEB_BUILD_DEPS:-}
fi

# The packages are root's otherwise, and outside, their owner couldn't delete them.
trap 'chown -R "$OWNER" /out' EXIT
cd "$(mktemp -d)"
curl -fsSL --retry 3 "https://github.com/$REPO/archive/refs/tags/$TAG.tar.gz" | tar -xz --strip-components 1

for tool in ${TOOLS:-}; do
  case $tool in
    node)
      # The version and the package manager that package.json asks for.
      want=$(python3 -c 'import json, re; print(re.search(r"\d+(\.\d+)*", json.load(open("package.json"))["engines"]["node"])[0])')
      node=$(curl -fsSL --retry 3 https://nodejs.org/dist/index.json | python3 -c '
import json, sys
print(next(r["version"] for r in json.load(sys.stdin) if (r["version"] + ".").startswith("v" + sys.argv[1] + ".")))' "$want")
      curl -fsSL --retry 3 "https://nodejs.org/dist/$node/node-$node-linux-$ARCH.tar.xz" | tar -xJ -C /usr/local --strip-components 1
      manager=$(python3 -c 'import json; print(json.load(open("package.json")).get("packageManager", "").split("+")[0])')
      [ -z "$manager" ] || npm install -g --silent "$manager"
      ;;
    rust)
      curl -fsSL --retry 3 https://sh.rustup.rs | sh -s -- -y --profile minimal
      . "$HOME/.cargo/env"
      ;;
    *) echo "Unknown tool $tool in apps/$1/app.env"; exit 1 ;;
  esac
done

bash -euo pipefail "/repo/apps/$1/build.sh"
ls /out/*."$KIND" > /dev/null || { echo "apps/$1/build.sh left no $KIND in \$OUT"; exit 1; }
