# ADR 0007 — Where a change goes, and how it is made

Status: accepted (2026-12-11)

## Context

ADRs 0001–0005 define the layers, the package, the update contract and the
split into core and plugins. What was missing is the question asked before
every change: *which* of these places does it belong to? Answered case by
case, personal settings ended up in the system, Fabric defaults were copied
into users' dotfiles, a package was listed in several places, and checks
that needed a missing tool skipped themselves quietly.

## Decision

**A change goes to the first place in this list that fits:**

| # | The change is … | It goes to | Rule |
|---|---|---|---|
| 1 | needed by every user for the desktop to be usable or to manage itself | **core**: `bin/`, `libexec/`, `shell/`, `share/`, `system/` | defaults are read from `/usr/share/fabric` (ADR 0003) |
| 2 | an integration of other software or a feature of its own that a user may not want | **plugin**: `plugins/<id>/` with `plugin.json` | the core knows no plugin by name (ADR 0005) |
| 3 | a program Fabric relies on | the package's **`depends`** (core needs it), **`optdepends`** (a feature shows itself when it is there), or a plugin's `depends` | Fabric configures a program through a default it reads or a vendor drop-in below `/usr`; when the program reads only its own file in a home folder, `fabric-user-init` creates that file once, if missing, and colour themes are generated files the user's config includes |
| 4 | a setting of the machine in `/etc` | **`fabric-setup`** | idempotent; it only adds or aligns, keeps a `.pre-fabric` copy of a file it edits and marks its lines; an update never runs it (ADR 0003) |
| 5 | one user's preference: a key, a bar layout, a menu row, an app | the **user's layer**: `~/.config/fabric/*.json`, `~/.config/hypr/user.lua`, `~/.config/bash/user.bash`, a user plugin in `~/.local/share/fabric/plugins/` | never in this repository; a dotfiles repository brings its own widgets and commands as a user plugin |
| 6 | a fact of one machine: a host name, an address, a monitor, a hardware quirk | the **user's dotfiles** (a host file loaded from `user.lua`) | Fabric reacts to hardware by detecting it, never by host name |

Not in this repository, ever: names of people or machines as settings,
addresses, credentials, and package lists of a person or a machine (ADR
0002). Examples in comments and documentation may name a host.

**A change is made the same way every time:**

1. `make check` passes. It needs `shellcheck` and `qmllint`; a missing tool
   fails the check instead of skipping it.
2. A change to `install.sh`, `fabric-setup`, the login, the lock screen,
   PAM, the firewall or the boot is tested in the test VM (`vm/`) before it
   is pushed, including a second run where a step must be idempotent. Other
   changes are tested in a running session.
3. `CHANGELOG.md` gets an entry under *Unreleased*: Added, Changed, Fixed or
   Removed, written for the user.
4. Documentation changes in the same commit: `README.md` or
   `shell/README.md` for behaviour, a new ADR for a decision (an ADR is
   superseded by a new one, never rewritten).
5. A default that users notice changes only in a minor version (ADR 0003).

## Consequences

- Every new file has one answer to "where", and a reviewer can point to the
  row it breaks.
- The user's dotfiles never copy a Fabric default; they hold only the
  difference, and every improved default still reaches them.
- `make check` cannot pass on a machine that lacks its tools.
