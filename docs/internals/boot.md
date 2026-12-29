# Boot and login screen

What `fabric-setup` places for the boot, and how the login screen works.

**What `fabric-setup` places for the boot**: the mkinitcpio drop-ins
`zz-fabric-plymouth.conf` and `zz-fabric-numlock.conf` (the `fabric-numlock`
hook runs before `encrypt` and sets num lock on the consoles when
`/etc/fabric/numlock` says on, or, without it, on a desktop chassis; Plymouth
26.134 reads keyboards through evdev + xkb and ignores those console flags, so
the hook also writes one Num Lock press into the first keyboard plymouthd has
open, unless the image was built with a Plymouth that exports
`ply_terminal_get_numlock_state`), a drop-in for `plymouth-quit.service` that
quits with `--retain-splash` and hides tty1's cursor, and greetd's
`config.toml`, whose initial session sends uwsm's output to `/dev/null`. It
runs `mkinitcpio -P` once at the end when a drop-in changed. The user's num
lock choice (`fabric-numlock set`) writes `~/.config/fabric/hypr/numlock.lua`
and reaches the initramfs only through a `fabric-setup` run. A drop-in on
greetd itself does not work: it makes greetd conflict with
`plymouth-quit.service`, but greetd stays ordered after
`plymouth-quit-wait.service`, which waits for Plymouth to quit, so the boot
hangs with greetd's start job waiting.

**The login screen after a logout**: greetd's `default_session` runs
`/usr/lib/fabric/fabric-greeter` as the system user `greeter`. It starts a
Hyprland of its own with `/usr/share/fabric/greetd/hyprland.lua` (the keyboard
layout from `/etc/vconsole.conf`, num lock as in the session, no animations),
which runs `fabric-greeter --shell`: Quickshell with
`/usr/share/fabric/shell/greeter.qml`, a second entry of the shell (`qs -p`),
so it reuses the shell's `Theme` and components. The screen is the boot
splash's picture: the Plymouth theme's `logo.png`, `entry.png` and `bullet.png`
on `#0f0d0d`, the user below the field (the autologin user first, then every
user with a UID from 1000 and a login shell; Up and Down choose), Reboot and
Shut down at the bottom right, and since r362 the desktop at the bottom left
when another one is installed. The password goes to greetd through
`Quickshell.Services.Greetd`; the session it names is
`/usr/lib/fabric/fabric-session` (since r361), the same as the boot's
autologin. Quickshell exits with 0 only after greetd took the session; any
other end makes `fabric-greeter` write the reason (exit code, environment, the
end of Quickshell's and Hyprland's logs) to `journalctl -t fabric-greeter` and
hand over to `agreety`, so a broken greeter never locks anyone out. The greeter
has no home: its files go to `$XDG_RUNTIME_DIR/fabric-greeter`, which ends with
its session. greetd reads `/etc/greetd/config.toml` only when it starts, so a
changed file takes effect at the next boot; restarting greetd would end the
running session.

**Boot hooks outside `/usr/lib/initcpio`**: the package ships `fabric-numlock`
in `/usr/share/fabric/initcpio`, because mkinitcpio's pacman hook rebuilds
every image whenever a package with files under `/usr/lib/initcpio` is
upgraded, which made every fabric-os update rebuild both images. `fabric-setup`
places the hook in `/etc/initcpio` (read before `/usr/lib/initcpio`) through
`/usr/lib/fabric/fabric-initcpio-sync`. The pacman hook
`80-fabric-initcpio.hook` (on any change below `usr/share/fabric/initcpio`)
runs `fabric-initcpio-sync --refresh`: it copies a hook only when HOOKS in
`/etc/mkinitcpio.conf` or a drop-in names it, and runs `mkinitcpio -P` only
when a file changed.
