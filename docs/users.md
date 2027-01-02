# Users

*Menu › Setup › User* (`fabric-user`) manages the accounts of the machine.
What protects your own account is in *Menu › Setup › Security*.

## User

- **Users** lists the accounts. Enter on one gives it admin rights, takes them
  back or deletes it.
- **Users › Add user** asks for a name, admin rights and a password. Fabric's
  defaults come at the first login (`fabric-user-init`), where a menu asks for
  the terminal, icons and the keyring (`fabric-welcome`). Log out to sign in as
  the new user. An autologin stays with the user
  `fabric-setup` named.
- **Admin rights** are membership in the group `wheel`. Fabric adds the sudo
  rule for that group (`/etc/sudoers.d/10-fabric-wheel`) when the system has
  none. Taking the rights back also ends passwordless sudo and Docker without
  sudo; a session that is open keeps the rights until logout. The last admin
  with a password can neither lose the rights nor be deleted.
- **Delete** asks whether the home folder goes too. A folder that stays belongs
  to root afterwards, because a later account may get the same number.
- **Password** changes your own, **Git** sets your name and e-mail for commits.

## Security

- **Firewall** holds the rules for connections from outside.
- **SSH › Server** lets machines on the local network log in here. **SSH › Agent**
  unlocks your own keys once per login, for connections to other machines.
- **FIDO2** and **Fingerprint** (with a reader) replace the password for sudo and
  admin prompts; the fingerprint also unlocks the screen.
- **Passwordless › Sudo** is for yourself only and off by default. While it is
  on, every program you run can become root without your noticing. The rule is
  `/etc/sudoers.d/90-fabric-nopasswd-<number of the account>`. Admin prompts on
  the desktop (polkit) still ask.
- **Passwordless › Docker** runs docker without sudo. The group `docker` is as good
  as root.
