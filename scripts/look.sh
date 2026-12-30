#!/bin/bash
# Finds the apps' releases that aren't in the index yet, and prints what the workflow's jobs need, as name=JSON lines:
# new, builds and tries. Warns about an app that can't be looked at, and goes on with the others.
# Usage: look.sh <file with the index's Packages, may be empty>
# APP and TAG in the environment: only this app, and this release of it. Needs gh and jq.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
. "$here/app.sh"
index=$1
# Where each package is tried: the newest of each. The glibc check stands for the older ones.
systems="ubuntu:26.04 fedora:45"

if [ -n "${TAG:-}" ] && [ -z "${APP:-}" ]; then echo "A tag needs an app" >&2; exit 1; fi
if [ -n "${APP:-}" ]; then
  [ -d "$here/../apps/$APP" ] || { echo "No app $APP" >&2; exit 1; }
  apps=$APP
else
  apps=$(cd "$here/../apps" && ls)
fi

new='[]' builds='[]' tries='[]'
skip() { echo "::warning::$app: $1; skipped" >&2; }
for app in $apps; do
  load_app "$app" || { skip "its app.env is wrong"; continue; }
  tag=${TAG:-$(gh api "repos/$REPO/releases/latest" --jq .tag_name)} || { skip "can't get the latest release of $REPO"; continue; }
  version=${tag#"$TAG_PREFIX"}
  [[ $tag == "$TAG_PREFIX"* && $version =~ ^[0-9]+(\.[0-9]+)+$ ]] || { skip "unexpected tag $tag"; continue; }
  if grep -qF "Filename: $app-v$version/" "$index"; then
    echo "$app $version: published already" >&2
    continue
  fi
  echo "$app $version: new" >&2
  new=$(jq -c --arg a "$app" --arg t "$tag" --arg v "$version" '. + [{app: $a, tag: $t, version: $v}]' <<< "$new")
  for arch in $ARCHES; do
    case $arch in x64) runner=ubuntu-latest ;; arm64) runner=ubuntu-24.04-arm ;; esac
    for build in $BUILDS; do
      builds=$(jq -c --arg a "$app" --arg t "$tag" --arg arch "$arch" --arg k "${build%%:*}" --arg r "$runner" \
        '. + [{app: $a, tag: $t, arch: $arch, kind: $k, runner: $r}]' <<< "$builds")
    done
    for system in $systems; do
      tries=$(jq -c --arg a "$app" --arg arch "$arch" --arg s "$system" --arg b "$BINARY" --arg r "$runner" \
        '. + [{app: $a, arch: $arch, system: $s, binary: $b, runner: $r}]' <<< "$tries")
    done
  done
done
printf '%s=%s\n' new "$new" builds "$builds" tries "$tries"
