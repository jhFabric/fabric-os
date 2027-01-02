# What Fabric OS changes on the machine

`fabric-setup` holds every change outside the package and the home folder, in
modules that are switched on and off one by one. `fabric-setup status` lists
them and needs no root; `fabric-setup --help` names them.

| Module | A first run takes it | It is refused when |
|---|---|---|
| `repo` (also `Color` and `ILoveCandy` in `pacman.conf`) | yes | never |
| `testing` | no | the module `repo` is off |
| `greeter` | yes | another display manager is enabled, or greetd has a configuration of its own |
| `autologin` | only with `--autologin USER` | the disk is not encrypted, or several people have an account |
| `splash` | yes | no `encrypt` hook, `sd-encrypt`, a boot loader other than systemd-boot, another Plymouth theme |
| `firewall` | yes | firewalld, nftables or iptables is enabled |
| `network` | no | NetworkManager has another `dns=`, openresolv, a `resolv.conf` written by hand |
| `power` | yes | tlp, tuned or auto-cpufreq is enabled; `power-profiles-daemon` is then masked, because any program asking for the power profile would start it in their place |
| `services` | yes | never; time sync is left out beside chrony or ntpd |
| `snapshots` | yes | snapper has no configuration for `/` |

Between the splash and the desktop Plymouth keeps its last frame, but only with
Fabric's login screen: SDDM's X server would wait for ever for its terminal.

The splash adds `quiet splash` to every systemd-boot entry of the running
system: same encrypted disk, root and subvolume. `power` also holds the logind
files (power key, lid), `splash` and `snapshots` one sudo rule each. Until r368
these came with the package; the update to the next version hands them to the
modules without a change in behaviour.

A module that is on stays on, also when a later run finds a reason above.

## Later runs

`sudo fabric-setup` puts the modules that are on in order again and adds
none. A service that was switched off by hand stays off;
`fabric-setup apply services` switches it on again.

A machine set up before the modules is recorded once, by the first command
that needs root or by `fabric-setup adopt`. Recording changes nothing on it.

## Undo

`/var/lib/fabric/setup/MODULE` keeps the files from before, a checksum of what
Fabric wrote and whether each service was enabled. `fabric-setup revert
MODULE` uses that:

- A file someone changed after Fabric wrote it stays, with a message.
- `pacman.conf` and ufw's rules lose Fabric's lines only.
- A service that was on before stays on. On a recorded machine nobody knows
  that for most services; they stay on and are named.
- The firewall goes off with its module if Fabric switched it on.
- The running session is not ended: the login screen changes at the next boot.

The `.pre-fabric` copies beside changed files stay ([recovery](backup-safety.md)).

## Removing Fabric OS

1. As each user, outside the Fabric session: `fabric-user-init --remove`.
2. `sudo fabric-setup revert --all`. Then enable another login screen, or the
   machine starts to a text login.
3. `sudo pacman -Rn $(pacman -Qq | grep ^fabric-)` removes the system, the login
   screen and the plugins. Not `-Rns`: that also takes everything that came as
   a dependency, NetworkManager for example. `pacman -Qdt` lists what is left
   over; keep what you use with `sudo pacman -D --asexplicit NAME`.

What stays: `~/.config/fabric`, the user's state, the colours in other apps and
the keyring.
