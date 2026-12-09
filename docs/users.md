# Users

User management is not built yet. Fabric OS will manage users once its
architecture is settled (one source of truth for settings, per-user and
system-wide); a family computer with several accounts is the case it is
meant for.

Until then:

- **Add a user:** `sudo useradd -m -G wheel NAME` (drop `-G wheel` for a user
  without admin rights), then `sudo passwd NAME`. The new home starts with
  Fabric's stub `~/.config/hypr/hyprland.lua` (from `/etc/skel`); the rest of
  the user's defaults come at the first login (`fabric-user-init`, run by
  Hyprland). The autologin stays with the user `fabric-setup` named; others
  sign in at the greeter after a logout.
- **Remove a user:** `sudo userdel -r NAME` removes the account and its home.
- **Git for the user:** *Menu › Setup › User › Git* sets name and e-mail in
  the user's own `~/.gitconfig`.
