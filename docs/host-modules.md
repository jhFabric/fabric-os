# What Fabric OS changes on the machine

`fabric-setup` holds every change outside the package and the home folder, in
modules that are switched on and off one by one. `fabric-setup status` lists
them and needs no root; `fabric-setup --help` names them.

| Module | A first run takes it | It is refused when |
|---|---|---|
| `repo` | yes | never |
| `greeter` | yes | another display manager is enabled, or greetd has a configuration of its own |
| `autologin` | only with `--autologin USER` | the disk is not encrypted, or several people have an account |
| `splash` | yes | no `encrypt` hook, `sd-encrypt`, a boot loader other than systemd-boot, another Plymouth theme |
| `numlock` | on a desktop machine | no `encrypt` hook |
| `firewall` | yes | firewalld, nftables or iptables is enabled |
| `network` | no | NetworkManager has another `dns=`, openresolv, a `resolv.conf` written by hand |
| `power` | yes | tlp, tuned or auto-cpufreq is enabled |
| `services` | yes | never; time sync is left out beside chrony or ntpd |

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

`fabric-setup revert --all` is the first step of removing Fabric OS. The
`.pre-fabric` copies beside changed files stay ([recovery](backup-safety.md)).
Before removing the login screen, enable another one, or the machine starts
to a text login.
