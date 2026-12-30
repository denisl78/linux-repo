# linux-repo

dnf and apt packages of apps whose releases don't come with a package repository, updated once a day, at
https://denisl78.github.io/linux-repo/.

| App | From | Package |
| --- | --- | --- |
| [Orca](https://github.com/stablyai/orca) | Its .rpm and .deb | `orca-ide` |
| [T3 Code](https://github.com/pingdotgg/t3code) | Its .deb; the .rpm is made from it | `t3code` |
| [pr2bar](https://github.com/denisl78/pr2bar) | Its .rpm and .deb, amd64 only | `pr2bar` |

amd64 and arm64, except where it says. Ubuntu 22.04, Debian 12 and Fedora 41, or later.

## Install

    # Ubuntu, Debian
    sudo wget -P /etc/apt/sources.list.d https://denisl78.github.io/linux-repo/linux-repo.sources
    sudo apt update && sudo apt install orca-ide t3code
    # Fedora
    sudo dnf config-manager addrepo --from-repofile=https://denisl78.github.io/linux-repo/linux-repo.repo
    sudo dnf install orca-ide t3code

New versions then come with your system's updates.

## How it works

`.github/workflows/publish.yml`, every day at 05:23 UTC:

1. **look**: for each app in `apps/`, takes its latest release (not pre-releases), and keeps the ones not in the index yet.
2. **fetch**: downloads the .deb and .rpm files and checks them against the sha512 values of the release's
   `latest-linux*.yml`, or, for a release without them, against the sha256 GitHub records for each file it holds. When there are no rpms, `scripts/deb2rpm.sh` makes them from the debs. Fails when a program needs
   a glibc newer than Ubuntu 22.04's.
3. **try**: installs each package on Ubuntu 26.04 and Fedora 45, and checks that the program finds its libraries.
4. **publish**: signs the rpms, puts each app that passed everywhere into a release `<app>-<tag>`, and makes the signed
   indexes of the last 3 versions of every app with `scripts/make-index.sh`. Keeps 5 releases of each app.
5. **site** and **deploy**: when the Pages site doesn't have this dnf index yet, makes it with `scripts/make-site.sh` and
   deploys it. Also on days without a new release, so that a run that stopped halfway is made up for.

The packages, 200 to 250 MB each, are too big for GitHub Pages, so they stay in this repository's releases:

- **dnf** reads the index from the Pages site, `rpm/`, whose `xml:base` points to the releases.
- **apt** looks for packages under the address of their index, so the index is a flat repository in the release `repo`.

## Add an app

Add `apps/<name>.env` (see the ones there), with the GitHub repository, the package's name and the program's path. If its
releases have no rpms, add the dependencies by Fedora's names, and the command to link. The checksums come from
electron-builder's `latest-linux.yml` and `latest-linux-arm64.yml` when the releases have them, else from GitHub's
record of each file. `ARCHES=amd64` is for an app built only for amd64, and `ASSETS` picks the app's files when its
releases also hold another app's (see `pr2bar.env`).

To publish one app's release by hand: `gh workflow run publish.yml -f app=orca -f tag=v1.4.327`.

[docs/setup.md](docs/setup.md) has what the workflow needs, once.
