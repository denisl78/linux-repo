# linux-repo

dnf and apt packages of apps, built from the source of their releases, updated once a day, at
https://denisl78.github.io/linux-repo/.

| App | Package | Architectures |
| --- | --- | --- |
| [T3 Code](https://github.com/pingdotgg/t3code) | `t3code` | amd64, arm64 |
| [pr2bar](https://github.com/denisl78/pr2bar) | `pr2bar` | amd64 |

Ubuntu 22.04, Debian 12 and Fedora 43, or later.

## Install

    # Ubuntu, Debian
    sudo wget -P /etc/apt/sources.list.d https://denisl78.github.io/linux-repo/linux-repo.sources
    sudo apt update && sudo apt install t3code pr2bar
    # Fedora
    sudo dnf config-manager addrepo --from-repofile=https://denisl78.github.io/linux-repo/linux-repo.repo
    sudo dnf install t3code pr2bar

New versions then come with your system's updates.

[Orca](https://github.com/stablyai/orca) isn't here, as it has its own repository. On Fedora:

    sudo tee /etc/yum.repos.d/orca-ide.repo <<'E'
    [orca-ide]
    name=Orca
    baseurl=https://downloads.orca.dev/rpm/stable
    enabled=1
    gpgcheck=1
    gpgkey=https://downloads.orca.dev/keys/orca-archive-keyring.asc
    E
    sudo dnf install orca-ide

On Ubuntu and Debian, install the .deb of [its latest release](https://github.com/stablyai/orca/releases/latest), which adds
the repository.

### Claude Desktop on Fedora

Anthropic only has a .deb, for Ubuntu and Debian, and its license doesn't let others pass it on, so the rpm isn't here
either. `local/claude-desktop.sh` gets the .deb from Anthropic, checks its signature, makes the rpm on your computer and
installs it. Anthropic doesn't support Fedora.

    sudo dnf install rpm-build binutils gnupg2
    curl -fsSLO https://raw.githubusercontent.com/denisl78/linux-repo/main/local/claude-desktop.sh
    bash claude-desktop.sh

It doesn't update with your system: run it again for a new version. It does nothing when there is none.

## How it works

`.github/workflows/publish.yml`, every day at 05:23 UTC:

1. **look**: for each app in `apps/`, takes its latest release (not pre-releases), and keeps the ones not in the index yet.
2. **build**: `scripts/build.sh` builds the release's source in a clean container, for each architecture and package kind
   the app's `app.env` lists. The debs build on Ubuntu 22.04, so that the programs need no newer glibc than its 2.35.
   These jobs run the apps' code and that of their dependencies, so they have no secrets and can't write.
3. **assemble**: `scripts/check.sh` checks that there is a deb and an rpm, of the release's version, for each architecture,
   makes the rpms the build didn't make from the debs (`scripts/deb2rpm.sh`), and fails when a program in the debs needs
   a glibc newer than 2.35.
4. **try**: installs each package on Ubuntu 26.04 and Fedora 45, for each architecture, and checks that the program finds
   its libraries.
5. **pick** and **publish**: signs the rpms, puts each app that passed everywhere into a release `<app>-<tag>`, and makes the signed
   indexes of the last 3 versions of every app with `scripts/make-index.sh`. Keeps 5 releases of each app.
   An app that fails is left out with a warning, and tried again the next day; the run doesn't fail.
6. **site** and **deploy**: when the Pages site doesn't have this dnf index yet, makes it with `scripts/make-site.sh` and
   deploys it. Also on days without a new release, so that a run that stopped halfway is made up for.

The packages, up to 250 MB each, are too big for GitHub Pages, so they stay in this repository's releases:

- **dnf** reads the index from the Pages site, `rpm/`, whose `xml:base` points to the releases.
- **apt** looks for packages under the address of their index, so the index is a flat repository in the release `repo`.

## Add an app

Add a folder `apps/<name>/` with two files. The workflow needs no change.

`app.env` says what the app is and what its build needs:

| Name | What | Default |
| --- | --- | --- |
| `REPO` | GitHub repository, whose latest release is built | |
| `PACKAGE` | The package's name | |
| `BINARY` | The program's path once installed | |
| `ARCHES` | Architectures: `x64`, `arm64` | both |
| `BUILDS` | Package kinds, and the image each builds in: `deb:ubuntu:22.04 rpm:fedora:43` | `deb:ubuntu:22.04` |
| `TAG_PREFIX` | What the release's tags have before the version | `v` |
| `TOOLS` | `node` (the version and package manager of the source's `package.json`), `rust` | none |
| `DEB_BUILD_DEPS`, `RPM_BUILD_DEPS` | Packages the build needs, for Ubuntu and Fedora | none |
| `RPM_REQUIRES`, `RPM_COMMAND`, `RPM_RECOMMENDS` | When the build makes no rpm: the dependencies by Fedora's names, and the command to link | |

`build.sh` builds the packages. It runs in the release's source, as root in the container, with `$VERSION`, `$TAG`, `$ARCH`
and `$KIND` (`deb` or `rpm`), and copies them to `$OUT`. For a Tauri app:

    cargo install tauri-cli --version "^2" --locked
    cargo tauri build --bundles "$KIND"
    cp target/release/bundle/"$KIND"/*."$KIND" "$OUT/"

Try it on your computer, with Docker, before you push:

    scripts/build.sh <name> v1.2.3 deb /tmp/packages

To publish one app's release by hand: `gh workflow run publish.yml -f app=t3code -f tag=v0.1.18`.

[docs/setup.md](docs/setup.md) has what the workflow needs, once.
