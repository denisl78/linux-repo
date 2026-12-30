#!/bin/bash
# Builds Orca's .deb and .rpm from a release's source with its local Linux build, for this computer's architecture, on
# Ubuntu 22.04, so that the programs need no newer glibc than its 2.35.
# Usage: orca.sh <tag> deb <new folder for the packages>
# Runs as root, in a clean ubuntu:22.04 container.
set -euo pipefail
tag=$1
mkdir "$3"
out=$(realpath "$3")
export DEBIAN_FRONTEND=noninteractive

apt-get update -q
apt-get install -yq --no-install-recommends build-essential ca-certificates curl git pkg-config python3 xz-utils rpm \
  python3-gi gir1.2-atspi-2.0 at-spi2-core xclip xdotool libsecret-1-dev libgtk-3-0 libnss3 libasound2 libgbm1

work=$(mktemp -d)
cd "$work"
curl -fsSL "https://github.com/stablyai/orca/archive/refs/tags/$tag.tar.gz" | tar -xz --strip-components 1

major=$(python3 -c 'import json; print(json.load(open("package.json"))["engines"]["node"])')
pnpm=$(python3 -c 'import json; print(json.load(open("package.json"))["packageManager"].split("+")[0])')
node=$(curl -fsSL https://nodejs.org/dist/index.json | python3 -c "import json, sys; print(next(r['version'] for r in json.load(sys.stdin) if r['version'].startswith('v$major.')))")
case $(uname -m) in x86_64) arch=x64 ;; aarch64) arch=arm64 ;; esac
curl -fsSL "https://nodejs.org/dist/$node/node-$node-linux-$arch.tar.xz" | tar -xJ -C /usr/local --strip-components 1
npm install -g --silent "$pnpm"
curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
. "$HOME/.cargo/env"

pnpm install --frozen-lockfile
ORCA_LINUX_BUILD_ARCH=$arch pnpm build:linux
cp dist/*.deb dist/*.rpm "$out/"
ls -l "$out"
