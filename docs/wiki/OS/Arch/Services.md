# Services

systemd starts and watches everything that runs in the background. Each
thing is a *unit*: a service (a program), a timer (a schedule), a socket (a
service started on first use), a mount.

| Command | What it does |
|---|---|
| `systemctl status name` | State and the last log lines of a unit |
| `sudo systemctl enable --now name` | Start it now and at every boot |
| `sudo systemctl disable --now name` | Stop it and keep it from starting |
| `systemctl --failed` | Units that failed |
| `systemctl list-timers` | Scheduled jobs and when they run next |
| `journalctl -u name -b` | A unit's log since this boot |
| `journalctl -p err -b` | Every error since this boot |

`systemctl --user …` does the same for the units of your own session:
the desktop runs as user units (Hyprland through uwsm, reminders as
transient timers).

## In Fabric OS

`fabric-setup` enables what a desktop needs, each only when its package is
installed: printing (`cups.socket`), mDNS (`avahi-daemon`), power profiles,
weekly TRIM (`fstrim.timer`), Bluetooth, time sync, USB printers (`ipp-usb`)
and the hardware page of Menu › Knowledge (`fabric-hardware.service`). DNS through
`systemd-resolved` is a choice: `sudo fabric-setup apply network`.
`fabric-setup status` shows what is on. A plugin
may name units of its own, enabled when it is installed. `fabric-doctor`
lists failed units and errors.

Sources: <https://wiki.archlinux.org/title/Systemd>,
<https://wiki.archlinux.org/title/Systemd/Journal>,
<https://wiki.archlinux.org/title/Systemd/Timers>.
