# ADR 0022 — Two channels, releases by tag, keys in a package

Status: accepted (2026-12-28). Supersedes "every push to main is a release" in
[ADR 0009](0009-updates-from-the-fabric-repository.md).

## Context

Every push reached every machine with its next update. Nobody could use a state
for some days before the others got it, the builds before were deleted at once,
the job that ran the tests also held the signing key, and that key could not be
changed without a command on every machine.

## Decision

- **A push to `main` goes to `[fabric-testing]`, a tag releases it to `[fabric]`.**
  A release takes the packages as they were tested; nothing is built again. It
  never goes back to an older build.
- **`testing` is a module of `fabric-setup`**, off unless chosen. Its section stands
  before `[fabric]`, so pacman prefers it; what is only in `[fabric]` (Quickshell)
  still comes from there.
- **The packages of the last three builds stay** in each repository.
- **The build has no secrets.** It hands its packages to a second job, which signs
  and publishes and runs nothing of the build. Actions are pinned by commit. Two
  builds of one commit give the same files, so anybody can check a package.
- **The keys pacman trusts come with the package `fabric-keyring`**, like Arch's own.
  A key is changed in two releases ([release](../release.md)).

## Consequences

- A fix reaches stable machines only after a tag.
- A machine that leaves testing keeps its version until `[fabric]` is newer;
  pacman does not go back by itself.
- `quickshell.yml` still publishes Quickshell alone, to `[fabric]`.
- Whoever holds the signing key can ship code to every machine. It is a secret of
  the GitHub environment `publish`, which only `main` and release tags may use; a
  copy belongs outside GitHub.
