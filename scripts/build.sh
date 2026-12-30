#!/bin/bash
# Builds one kind of package of an app's release from its source, for this computer's architecture, in a clean container
# of the system that BUILDS in its app.env names. The same here as in the workflow.
# Usage: build.sh <app> <tag> <deb or rpm> <new folder for the packages>
# Needs docker. DOCKER_ARGS in the environment: more arguments for docker run, such as --memory=8g.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
. "$here/app.sh"
app=$1 tag=$2 kind=$3
load_app "$app"
image=
for build in $BUILDS; do [ "${build%%:*}" != "$kind" ] || image=${build#*:}; done
[ -n "$image" ] || { echo "apps/$app/app.env has no $kind in BUILDS"; exit 1; }
mkdir "$4"
out=$(realpath "$4")

# label=disable: on Fedora, SELinux keeps containers from the folders otherwise.
# shellcheck disable=SC2086
docker run --rm --security-opt label=disable -v "$here/..:/repo:ro" -v "$out:/out" \
  -e "OWNER=$(id -u):$(id -g)" ${DOCKER_ARGS:-} "$image" bash /repo/scripts/build-inside.sh "$app" "$tag" "$kind"
ls -l "$out"
