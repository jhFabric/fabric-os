# Users

*Menu › Setup › User* (`fabric-user`) manages the accounts of the machine and
your own security settings.

- **Users** lists the accounts. Enter on one gives it admin rights, takes them
  back or deletes it.
- **Add user** asks for a name, admin rights and a password. Fabric's
  defaults come at the first login (`fabric-user-init`), where a menu asks for
  the three choices below. Log out to sign in as the new user. An autologin stays with the user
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
- **Fabric in the terminal** adds one line to `~/.bashrc` that loads the prompt,
  short commands and history search. A `~/.bashrc` that is a link is left alone.
- **Fabric icons, no system sounds** sets the icon theme and turns event sounds
  and the bell off, in GNOME programs too. Switching it off brings the former
  settings back.
- **Keyring without a password** lets apps keep sign-ins without asking. Only an
  encrypted disk protects it then. The row is there while you have no keyring;
  Fabric never changes or removes an existing one.
- **Password, Fingerprint, FIDO2, SSH Agent, Sudoless Docker, Git** are the
  other settings of your own account.
