#!/bin/bash
# Builds pr2bar's .deb or .rpm from a release's source, as pr2bar's own workflow does: the deb on Ubuntu 22.04, so that it
# needs no newer glibc than 2.35, and the rpm on Fedora, whose WebKit and other libraries it links to.
# Usage: pr2bar.sh <tag> <deb or rpm> <new folder for the package>
# Runs as root, in a clean ubuntu:22.04 container for the deb, or fedora:43 for the rpm.
set -euo pipefail
tag=$1 kind=$2
mkdir "$3"
out=$(realpath "$3")

case $kind in
  rpm)
    dnf install -y --setopt=install_weak_deps=False git rust cargo python3 gcc tar \
      webkit2gtk4.1-devel libappindicator-gtk3-devel librsvg2-devel libxdo-devel dbus-devel
    ;;
  deb)
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -q
    apt-get install -yq --no-install-recommends build-essential ca-certificates curl file git pkg-config python3 \
      libwebkit2gtk-4.1-dev libayatana-appindicator3-dev librsvg2-dev libxdo-dev libdbus-1-dev
    curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
    . "$HOME/.cargo/env"
    ;;
  *) echo "Unknown kind: $kind"; exit 1 ;;
esac

work=$(mktemp -d)
cd "$work"
curl -fsSL "https://github.com/denisl78/pr2bar/archive/refs/tags/$tag.tar.gz" | tar -xz --strip-components 1
cd rust
cargo install tauri-cli --version "^2" --locked
cd crates/pr2bar
cargo tauri build --bundles "$kind"
cp ../../target/release/bundle/"$kind"/*."$kind" "$out/"
ls -l "$out"
