# Users

User management is not built yet. Fabric OS will manage users once its
architecture is settled (one source of truth for settings, per-user and
system-wide); a family computer with several accounts is the case it is
meant for.

Until then:

- **Add a user:** `sudo useradd -m -G wheel NAME` (drop `-G wheel` for a user
  without admin rights), then `sudo passwd NAME`. The new user runs
  `install/install-defaults.sh` from the Fabric OS repository once, or gets
  the defaults when that becomes part of the system.
- **Remove a user:** `sudo userdel -r NAME` removes the account and its home.
- **Git for the user:** *Menu › Setup › User › Git* sets name and e-mail in
  the user's own `~/.gitconfig`.
