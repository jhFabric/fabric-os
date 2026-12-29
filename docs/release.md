# Releases

| Channel | Filled by | Section in `pacman.conf` |
|---|---|---|
| testing | every push to `main` | `[fabric-testing]` |
| stable | a tag | `[fabric]` |

A machine joins testing with `sudo fabric-setup apply testing` and leaves it with
`sudo fabric-setup revert testing`; then update. Why it is so:
[ADR 0022](adr/0022-two-channels.md).

## Release a build

1. The build is in testing (the workflow *repo* for that commit is green) and
   runs on a testing machine. Before one that touches packages, setup, login, lock
   or sleep, `vm/matrix.sh` passes.
2. Tag the commit with its version, `vVERSION.rBUILD`, and push the tag:

   ```bash
   tag=v$(git show origin/main:VERSION).r$(git rev-list --count origin/main)
   git tag "$tag" origin/main && git push origin "$tag"
   ```

   The workflow refuses a wrong name, a commit that is not on `main`, a build that
   testing no longer has (it keeps three) and one older than the released.

## Go back

The packages of the last three builds stay in the repository, those a machine had
in `/var/cache/pacman/pkg`: `sudo pacman -U FILE …` with `fabric-os` and
`fabric-greeter` of the same build. Better is a new commit with the fix.

## The signing key

The private key is the secret `FABRIC_REPO_KEY` of the GitHub environment `publish`.
Only runs of `main` and of tags `v*.r*` may use that environment, so no other
branch gets at the key. The public keys are in
`share/keys/` and reach the machines with the package `fabric-keyring`.

To change it:

1. Make the new key. Add its public half to `repo.asc` and its fingerprint to
   `trusted`; keep the old one in both. Raise `pkgver` in
   `pkg/fabric-keyring/PKGBUILD`. Release this, still signed with the old key.
2. When the machines have it: put the new key into the secret and its fingerprint
   into `repo.fingerprint`. Release.
3. Later: move the old fingerprint from `trusted` to `revoked`, keep its key in
   `repo.asc`, raise `pkgver`, release.

If the key was stolen, there is no time for step 2: whoever has it can sign, too.
Do all steps at once and tell the users to import the new key by hand
([install](install.md)).

`tests/publish.sh` goes through a release and a change of keys with throwaway keys.
