#!/bin/bash
# Builds T3 Code's .deb from a release's source, for this computer's architecture, on Ubuntu 22.04, so that the programs
# need no newer glibc than its 2.35. scripts/deb2rpm.sh makes the rpm from it.
# Usage: t3code.sh <tag> deb <new folder for the package>
# Runs as root, in a clean ubuntu:22.04 container.
set -euo pipefail
tag=$1
mkdir "$3"
out=$(realpath "$3")
export DEBIAN_FRONTEND=noninteractive

apt-get update -q
apt-get install -yq --no-install-recommends build-essential ca-certificates curl git pkg-config python3 xz-utils \
  libsecret-1-dev imagemagick rpm libgtk-3-0 libnss3 libasound2 libgbm1 libdbus-1-dev

work=$(mktemp -d)
cd "$work"
curl -fsSL "https://github.com/pingdotgg/t3code/archive/refs/tags/$tag.tar.gz" | tar -xz --strip-components 1

node=$(python3 -c 'import json; print(json.load(open("package.json"))["engines"]["node"])')
pnpm=$(python3 -c 'import json; print(json.load(open("package.json"))["packageManager"])')
case $(uname -m) in x86_64) arch=x64 ;; aarch64) arch=arm64 ;; esac
curl -fsSL "https://nodejs.org/dist/v$node/node-v$node-linux-$arch.tar.xz" | tar -xJ -C /usr/local --strip-components 1
npm install -g --silent "$pnpm"
curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
. "$HOME/.cargo/env"

# T3 Code's glibc check after packaging fails on any readelf warning, and Ubuntu 22.04's readelf warns that it can't load
# the split debug info of the bundled libvulkan. Only that warning goes; the check still reads the glibc each file needs.
cat > /usr/local/bin/readelf <<'WRAPPER'
#!/bin/bash
exec 3>&1
/usr/bin/readelf "$@" 2>&1 >&3 3>&- | grep -v 'Warning: Unable to load dwo file' >&2
exit "${PIPESTATUS[0]}"
WRAPPER
chmod +x /usr/local/bin/readelf

pnpm install --frozen-lockfile
# The source's package.json has the version before the release's; T3 Code's release workflow passes it like this.
T3CODE_DESKTOP_VERSION=${tag#v} pnpm exec node scripts/build-desktop-artifact.ts --platform linux --target deb --arch "$arch"
find . -path ./node_modules -prune -o -name '*.deb' -newer package.json -print | xargs -r cp -t "$out"
ls -l "$out"
