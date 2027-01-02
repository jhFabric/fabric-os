# Boot and login screen

What `fabric-setup` places for the boot, and how the login screen works.

**What `fabric-setup` places for the boot**: the mkinitcpio drop-in
`zz-fabric-plymouth.conf`, a drop-in for `plymouth-quit.service` that
quits with `--retain-splash` and hides tty1's cursor, and greetd's
`config.toml`, whose initial session sends uwsm's output to `/dev/null`. It
runs `mkinitcpio -P` once at the end when a drop-in changed. A drop-in on
greetd itself does not work: it makes greetd conflict with
`plymouth-quit.service`, but greetd stays ordered after
`plymouth-quit-wait.service`, which waits for Plymouth to quit, so the boot
hangs with greetd's start job waiting.

**The login screen after a logout**: greetd's `default_session` runs
`/usr/lib/fabric/fabric-greeter` as the system user `greeter`. It starts a
Hyprland of its own with `/usr/share/fabric/greetd/hyprland.lua` (the keyboard
layout from `/etc/vconsole.conf`, no animations),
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
