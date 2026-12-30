# linux-repo

dnf and apt packages of apps, built from the source of their releases, updated once a day, at
https://denisl78.github.io/linux-repo/.

| App | Package | Architectures |
| --- | --- | --- |
| [Orca](https://github.com/stablyai/orca) | `orca-ide` | amd64, arm64 |
| [T3 Code](https://github.com/pingdotgg/t3code) | `t3code` | amd64, arm64 |
| [pr2bar](https://github.com/denisl78/pr2bar) | `pr2bar` | amd64 |

Ubuntu 22.04, Debian 12 and Fedora 41, or later.

## Install

    # Ubuntu, Debian
    sudo wget -P /etc/apt/sources.list.d https://denisl78.github.io/linux-repo/linux-repo.sources
    sudo apt update && sudo apt install orca-ide t3code pr2bar
    # Fedora
    sudo dnf config-manager addrepo --from-repofile=https://denisl78.github.io/linux-repo/linux-repo.repo
    sudo dnf install orca-ide t3code pr2bar

New versions then come with your system's updates.

## How it works

`.github/workflows/publish.yml`, every day at 05:23 UTC:

1. **look**: for each app in `apps/`, takes its latest release (not pre-releases), and keeps the ones not in the index yet.
2. **build**: runs `build/<app>.sh` in a container for each architecture and package kind the app's file lists. The
   script downloads the release's source and builds with the app's own tools. The debs build on Ubuntu 22.04, so that
   the programs need no newer glibc than its 2.35; pr2bar's rpm builds on Fedora, as pr2bar's own workflow does. These
   jobs run the apps' code and that of their dependencies, so they have no secrets and can't write.
3. **assemble**: checks that each app has its deb and rpm, of the release's version, for each architecture, makes the
   rpms the build didn't make from the debs (`scripts/deb2rpm.sh`), and fails when a program needs a glibc newer than
   2.35.
4. **try**: installs each package on Ubuntu 26.04 and Fedora 45, and checks that the program finds its libraries.
5. **publish**: signs the rpms, puts each app that passed everywhere into a release `<app>-<tag>`, and makes the signed
   indexes of the last 3 versions of every app with `scripts/make-index.sh`. Keeps 5 releases of each app.
6. **site** and **deploy**: when the Pages site doesn't have this dnf index yet, makes it with `scripts/make-site.sh` and
   deploys it. Also on days without a new release, so that a run that stopped halfway is made up for.

The packages, 200 to 250 MB each, are too big for GitHub Pages, so they stay in this repository's releases:

- **dnf** reads the index from the Pages site, `rpm/`, whose `xml:base` points to the releases.
- **apt** looks for packages under the address of their index, so the index is a flat repository in the release `repo`.

## Add an app

Add `apps/<name>.env` (see the ones there): the GitHub repository, the package's name, the program's path, the
architectures, and which package kinds build on which system. Then `build/<name>.sh <tag> <kind> <folder>`, which builds
the release's source in that clean container, as root, and puts the package in the folder. When the build makes no rpm,
add the rpm's dependencies by Fedora's names, and the command to link.

To publish one app's release by hand: `gh workflow run publish.yml -f app=orca -f tag=v1.4.327`.

[docs/setup.md](docs/setup.md) has what the workflow needs, once.
