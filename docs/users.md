# Users

*Menu › Setup › User* (`fabric-user`) manages the accounts of the machine and
your own security settings.

- **Users** lists the accounts. Enter on one gives it admin rights, takes them
  back or deletes it.
- **Add user** asks for a name, admin rights and a password. The new home
  starts with Fabric's stub `~/.config/hypr/hyprland.lua` (from `/etc/skel`);
  the rest of the defaults come at the first login (`fabric-user-init`). Log
  out to sign in as the new user. An autologin stays with the user
  `fabric-setup` named.
- **Admin rights** are membership in the group `wheel`. Fabric adds the sudo
  rule for that group (`/etc/sudoers.d/10-fabric-wheel`) when the system has
  none. Taking the rights back also ends passwordless sudo and Docker without
  sudo; a session that is open keeps the rights until logout. The last admin
  with a password can neither lose the rights nor be deleted.
- **Delete** asks whether the home folder goes too. A folder that stays belongs
  to root afterwards, because a later account may get the same number.
- **Passwordless sudo** is for yourself only and off by default. While it is
  on, every program you run can become root without your noticing. The rule is
  `/etc/sudoers.d/90-fabric-nopasswd-<number of the account>`. Admin prompts on
  the desktop (polkit) still ask.
- **Password, Fingerprint, FIDO2, SSH Agent, Sudoless Docker, Git** are the
  other settings of your own account.
