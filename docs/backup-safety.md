# File recovery during setup

An explicit setup can change the login configuration, services, resolver,
firewall, package policy and boot images. Test in a disposable VM first.
`fabric-setup status` names conflicts, `fabric-setup revert` undoes a module
([host modules](host-modules.md)). A package upgrade can
also refresh a previously enabled initcpio hook.

For configuration files replaced by Fabric, the internal
`/usr/lib/fabric/fabric-host-files` helper preserves the first adjacent
`.pre-fabric` copy. Later changes get a nanosecond suffix. A collision stops
the write. Identical contents skip replacement. Existing links are preserved
as links where a tool replaces a link, including the resolver. Direct file
writes reject symbolic links. Files are staged in the destination directory
tree before atomic replacement. Keep the helper behind normal administrator
authentication when handling system files. It accepts arbitrary paths.

- Setup reads the current pacman configuration for both edits. A legacy
  backup containing Fabric's cosmetic settings may already have lost the
  original. Verify it against an independent snapshot before restoring.
- The splash edit requires an installer filename, title and kernel, a single
  options line and a matching encrypted root identifier from the running
  kernel. Other entries stay unchanged. Logind reads vendor drop-ins
  from the package. Setup leaves local logind files alone.
- DNS changes require Fabric's header on an existing drop-in. Hostname
  changes only edit matching aliases on the local 127.0.1.1 line.
- Fingerprint and FIDO2 setup preflight both PAM services. An absent local
  stack starts from the vendor file. A missing vendor file stops setup.
  Only exact marked rule pairs can be removed. Unmarked rules from older
  versions and modified blocks require administrator review. Shared FIDO2
  mappings also require manual review. Treat backups as private.
- User initialisation preserves existing Bash and legacy Hyprland files.
  Older directories and scripts moved aside use unique private directories
  under the user's Fabric state.

## Recovery

In a VM snapshot or from a trusted rescue environment, compare the affected
path and all its backup versions with the last known working snapshot.
Check link targets with `readlink` and permissions and ownership with
`stat`. For a verified copy, use `cp -aT -- "$backup" "$staged"` into a fresh
private staging directory on the destination filesystem, verify again, then
replace the destination with `mv -T -- "$staged" "$destination"`. Preserve
the current version before doing so. For a newly created override with no
previous local file, verify the vendor default before removing the override.

Replacement is atomic per file. A crash between PAM writes can leave the
pair inconsistent. Check both services and the corresponding credential
store before retrying. Keep a working rescue session until authentication
has been verified in the VM. Backups cover configuration files. They cannot
reverse keyring changes, hardware enrolment, external tool
side effects or generated boot images. Use an independent snapshot for
those. Rebuild affected boot images and verify both boot paths in the VM.

### Leftover staging directories after a hard kill

Every replacement stages its new content in a private `tmpXXXXXXXX`
directory (mode 700) next to the target file and removes it on the way out.
A hard kill (SIGKILL, power loss) skips that cleanup, so such a directory
can be left behind next to any replaced file, including in `/etc/pam.d`.
The target file itself is replaced atomically and is never half-written.

Recognize them with `ls -ld /etc/pam.d/tmp*` (and the same next to other
replaced files): root-owned mode-700 directories named `tmp` plus eight
random characters, holding a staged `new` file or a `backup` copy. They are
inert leftovers, not a running operation.

Remove them only when no Fabric write is running: check that nothing holds
`/run/fabric-setup.lock` or `/run/fabric-pam.lock` (`sudo lslocks`, or
`sudo fuser /run/fabric-setup.lock /run/fabric-pam.lock`) and that no
`fabric-setup`, `fabric-host-files` or `fabric-security` process exists
(`pgrep -af fabric`). A staging directory of a live write must not be
touched. When the coast is clear, verify the target files (against their
`.pre-fabric` backups when unsure), then delete the directories by their
exact names, for example `sudo rm -rf -- /etc/pam.d/tmpAb12Cd34`. Setup
never deletes leftovers automatically.
