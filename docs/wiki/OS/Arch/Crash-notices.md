# Crash notices

When one of your programs crashes (it dumps core) or the kernel ends it for
lack of memory, a notification says which one. A click on a crash notice
opens its details (`coredumpctl info`) in a terminal window: the signal,
the command line and the stack trace.

Only your own programs are named; a system service's crash shows in Menu ›
Toolbox › System Manager › System check. A program that crashes again and
again is named once a minute.

The user unit `fabric-crash` runs `fabric-crash-watch` in a Fabric session. It
reads the journal (systemd-coredump, the kernel's out-of-memory kills). If you
do not want the notices:

```bash
systemctl --user mask --now fabric-crash
```

`unmask` brings them back at the next login. Whoever had switched them off
while they were a plugin still gets none, as long as `crash` stands under
`disabled` in `~/.config/fabric/plugins.json`.
