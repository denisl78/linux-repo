#!/bin/bash
# Makes the Pages site out of make-index.sh's rpm.tar: the dnf index, the key, and the files that add the dnf and apt
# repositories.
# Usage: make-site.sh <rpm.tar> <new folder> <address it will be served at> <address of the apt index>
# Checks the index against the only secret key in GNUPGHOME, and publishes that key. Needs gnupg.
set -euo pipefail
url=${3%/} apt=${4%/}
mkdir "$2"
out=$(realpath "$2")
key=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1 == "fpr" { print $10; exit }')
gpg --batch --armor --export "$key" > "$out/linux-repo.asc"

tar -xf "$1" -C "$out" --no-same-owner --no-same-permissions rpm/repodata
gpg --batch --verify "$out/rpm/repodata/repomd.xml.asc" "$out/rpm/repodata/repomd.xml"
cat > "$out/linux-repo.repo" <<REPO
[linux-repo]
name=linux-repo
baseurl=$url/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$url/linux-repo.asc
metadata_expire=6h
REPO

# apt looks for packages under the address of their index, so the index is a flat repository in the release "repo",
# and Suites names that release.
{
  printf 'Types: deb\nURIs: %s/\nSuites: repo/\nSigned-By:\n' "$apt"
  sed 's/^$/./; s/^/ /' "$out/linux-repo.asc"
} > "$out/linux-repo.sources"
