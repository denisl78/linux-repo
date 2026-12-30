#!/bin/bash
# Makes the signed dnf and apt indexes of the packages in <folder>/<tag>/, which are served at <download url>/<tag>/.
# Usage: make-index.sh <folder> <new folder> <download url>
# Signs with the only secret key in GNUPGHOME. Needs createrepo-c, apt-utils and gnupg (Ubuntu's names).
# Out: apt/, a flat apt repository without its packages, and rpm.tar, the rpm/repodata/ folder for make-site.sh.
set -euo pipefail
in=$(realpath "$1") url=${3%/}
mkdir "$2"
out=$(realpath "$2")
key=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1 == "fpr" { print $10; exit }')

# dnf: a release can't hold a folder, so the index goes to Pages, and xml:base sends dnf to the releases for the packages.
mkdir "$out/rpm"
createrepo_c --quiet --baseurl "$url/" --outputdir "$out/rpm" "$in"
gpg --batch --local-user "$key" --armor --detach-sign "$out/rpm/repodata/repomd.xml"
tar -cf "$out/rpm.tar" -C "$out" rpm
rm -r "$out/rpm"

# apt: a flat repository, as apt looks for a package's Filename under the address of its index, which is then a release.
mkdir "$out/apt"
cd "$in"
for d in */; do
  apt-ftparchive packages "${d%/}"
done > "$out/apt/Packages"
cd "$out/apt"
gzip -9nk Packages
o=APT::FTPArchive::Release
apt-ftparchive -o $o::Origin=linux-repo -o $o::Label=linux-repo -o $o::Suite=repo -o $o::Codename=repo -o "$o::Architectures=amd64 arm64" release . > "$out/Release"
mv "$out/Release" Release
gpg --batch --local-user "$key" --clearsign --output InRelease Release
gpg --batch --local-user "$key" --armor --detach-sign --output Release.gpg Release
