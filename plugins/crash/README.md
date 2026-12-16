# Crash notices

When one of your programs crashes (it dumps core) or the kernel ends it for
lack of memory, a notification says which one. A click on a crash notice
opens its details (`coredumpctl info`) in a terminal window: the signal,
the command line and the stack trace.

Only your own programs are named; a system service's crash shows in Menu ›
Toolbox › System Manager › System check. A program that crashes again and
again is named once a minute. `fabric-crash-watch` reads the journal
(systemd-coredump, the kernel's out-of-memory kills) and is started with
the session; switched off, it is quiet at once, switched on again, it
starts at the next login.
