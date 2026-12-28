# ADR 0009 — Fabric OS is updated from its own pacman repository

Status: accepted (2026-12-13). Supersedes the part of ADR 0002 that builds
the package on every machine from its own checkout. "Every push to main is a
release" is superseded by [ADR 0022](0022-two-channels.md).

## Context

Until now every machine built `fabric-os` and its plugins from a git
checkout (`git pull && ./install.sh --update`). A feature built and pushed on
one machine reached another only when someone pulled and rebuilt there by
hand; *Menu › Update* and the update notice could not see Fabric OS at all.
A desktop environment for Arch is updated like the rest of the system.

## Decision

- **An own repository, `[fabric]`.** On every push to `main` the workflow
  `.github/workflows/repo.yml` runs `make check`, builds `fabric-os` and
  every `fabric-plugin-*` from that commit, signs each package and the
  database, and replaces the assets of the GitHub release `repo`:
  `https://github.com/jhFabric/fabric-os/releases/download/repo`. The
  repository on GitHub is public, so pacman fetches without credentials.
- **Every push to main is a release.** `make check` (and the VM for
  install/setup/login/lock/firewall/boot changes, ADR 0007) comes before the
  push; there is no separate tag step. The version stays `VERSION` plus the
  commit count, so every push is an upgrade.
- **Packages that are not Fabric's own** (`pkg/extras.sh`, since 2026-12-26):
  the icon theme `yaru-icon-theme`, and `quickshell` while Arch's build does
  not match its Qt. `.github/workflows/quickshell.yml` looks every six hours
  and publishes or withdraws that one package, from the recipe pinned in
  `share/quickshell/`, without a push; the build runs in a job without the
  signing key, and `pkg/publish-quickshell.sh` signs nothing else. This is the
  only release without a push to `main`. pacman takes `quickshell` from Arch
  first, so `fabric-quickshell-rebuild` asks for `fabric/quickshell`.
- **Its own signing key.** The public key and its fingerprint ship in the
  package (`/usr/share/fabric/keys/`); the private key is the repository
  secret `FABRIC_REPO_KEY` and is used for nothing else. pacman requires the
  signatures (`SigLevel = Required DatabaseRequired`).
- **`fabric-setup` adds the repository** (key into pacman's keyring, signed
  locally; `[fabric]` appended to `/etc/pacman.conf`). Writing `/etc` stays
  with `fabric-setup`, as the update contract requires. `--no-repo` leaves
  it out for a machine that is updated only from a checkout.
- **Updates go through the normal path.** `checkupdates` sees new Fabric
  versions, so the update notice names them; `fabric-update` gets them with
  `-Syu` and afterwards, when `fabric-os` changed, runs `fabric-user-init`,
  `hyprctl reload` and `fabric-shell-restart --if-running`.
- **Upstream and the user's layer stay apart.** The system's code and all
  of Fabric's plugins live only upstream, in this repository; they are
  changed by a commit here, never on a machine. What a user chooses for
  their own system (bar layout, bindings, colour theme, hooks, plugins
  switched off, packages) stays in their layer (`~/.config/fabric`, their
  dotfiles) as ADR 0001 and 0003 lay out. An update never writes there.

## Consequences

- Building a feature on one machine and pushing it puts it on every other
  machine with its next *Menu › Update › All*; no checkout is needed there.
- `./install.sh --update` from a checkout stays the developer's way to try
  an unpushed change. A build of the pushed commit has the same version as
  the repository's, so pacman does not replace one with the other.
- Every push makes every plugin package a new version, also unchanged ones;
  they are small.
- Older builds are removed from the release; a rollback uses pacman's cache
  (`/var/cache/pacman/pkg`) or a snapshot.
- The first install still builds locally (`./install.sh`); from then on the
  repository takes over. Existing machines get the repository with one
  `sudo fabric-setup`.
- Anyone with write access to `main` or the secret can ship code that runs
  on every Fabric OS machine as root at install time; both stay with the
  owner of the repository.
