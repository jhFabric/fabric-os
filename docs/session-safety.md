# Session safety and recovery

## Process ownership

The Hyprland start hook asks the UWSM user manager for
`fabric-shell.service`. The user manager must have imported WAYLAND_DISPLAY
and HYPRLAND_INSTANCE_SIGNATURE. Both services follow graphical-session.target
and have no enablement in other desktops. One graphical session per user is
assumed. Quickshell's no-duplicate flag protects a pre-existing instance.
A legacy unmanaged shell or a fork without the new IPC methods cannot be
automatically replaced. Complete the transition at the next normal login.

The service uses [systemd restart and rate limits](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html).
Restart=always covers a cooperative exit (75) as well as clean unexpected
exits. Stopping the unit at logout suppresses automatic restart. Five starts
within 60 seconds (`StartLimitIntervalSec=60`, `StartLimitBurst=5`) limit
shell failures, see [the start limit](#when-the-shell-gives-up).
A crash or signal leaves a compositor-specific recovery marker for the next start. This can lock a previously unlocked
desktop. Quickshell's own crash handler is switched off for the service
(QS_DISABLE_CRASH_HANDLER): it starts the shell again in the same process,
so systemd would see neither the failure nor a reason to lock. Crash
evidence is the [journal entry](#crashes-without-a-core-dump).
Recovery requires Hyprland's existing
allow_session_lock_restore setting and a working new client. A wedged process
stays in place until a [lock request](#a-lock-request-while-the-shell-hangs)
finds it.

One NetworkEvents singleton shares nmcli monitor across Network and
WireGuard widgets. UpdateNotice owns one session bus monitor. The sleep
watcher forwards resume through IPC. The shell's control group contains
the monitors and is cleaned up on exit. Use Run.app or uwsm app for an
independent application. Custom plugins that start long-lived children
directly need the same separation.

## When the shell gives up

When another start would exceed the limit of five starts within 60 seconds,
systemd stops starting the shell and marks the unit `failed`
(`start-limit-hit`). `OnFailure` then starts fabric-lock-hold.service. Its
client (`libexec/fabric-lock-hold`) asks Hyprland for the session lock only
when the failed shell left a crash or lock-request marker and the compositor
is not already locked; otherwise it ends without changing the lock. On a
request, input is blocked from the request on, and the screen is covered
[at once](#no-desktop-while-a-lock-changes-hands). The client waits for the
confirmation, which comes after five seconds without a lock surface, and ends
without unlocking, so Hyprland keeps every screen covered. The client has no
window and checks no password. Hyprland shows its own page, "the lockscreen
app died". Open programs keep running.

- Until the limit is reached the shell restarts about once a second. If every
  shell dies before it can lock, the desktop stays usable for that time, about
  seven seconds in the test VM.
- RestartMode=direct keeps OnFailure from firing at every single restart. The
  client also ends without a lock when the shell is not `failed`, when neither
  a crash nor a lock request left a marker (six requested restarts), and when
  the compositor is already locked. Hyprland would otherwise take the lock from
  the client that holds it, and its password field with it. For the same reason
  never start a second lock program while the screen is locked.
- `fabric-ipc lock lock` (the key) and `lock cover` (the lid) use the same
  service once the unit has failed. Status 0 then means that the compositor
  confirmed the lock.
- Without an answer the client ends after twelve seconds with status 124 and
  a message in `journalctl --user -u fabric-lock-hold`. It is not repeated.
- A shell that cannot start at all, for example with a broken Quickshell,
  leads here right after the login.

The way back, from a TTY (Ctrl+Alt+F3) or over SSH, as the session user:

```bash
systemctl --user reset-failed fabric-shell
systemctl --user start fabric-shell
```

The new shell takes the lock over, then the password unlocks as usual (from a
TTY go back with Ctrl+Alt+F1). `fabric-shell-restart` alone does not help, it
ends with 124 because the limit still holds. The command on Hyprland's page
opens the session without the shell and without a password on that screen; use
the two commands above instead. If the shell fails again, read
`journalctl --user -u fabric-shell` before the next attempt.

## No desktop while a lock changes hands

After every lock request Hyprland waits for the first picture of the lock
screen. For `misc:lockdead_screen_delay` (1000 ms by default) it draws the
desktop meanwhile, even if the session was locked before. In the test VM the
desktop was visible for four to six frames at 75 Hz when a restarted shell took
over the lock of a crashed one, and for a second after a request of
fabric-lock-hold. Input did not reach the programs.

Fabric sets the delay to 0 (`share/hypr/hyprland.lua`), so Hyprland's own page
covers the screen until the lock screen is there. Do not raise the value or set
`misc:session_lock_xray` in a personal Hyprland file, both uncover a locked
session. Two side effects:

- The page also shows for an instant at every ordinary lock, one or two frames
  in the test VM.
- Hyprland loads that page first, so the confirmation came about 70 ms later
  there.

## If the focused output is removed while locked

If the output holding the lock screen's keyboard focus is removed, keys no
longer reach the password field, including Escape and password characters.
The screen remains locked. Moving the pointer to a remaining output restores
input immediately.

## Lock requests while the shell is replaced

`fabric-ipc lock lock` (the key, the menu, the launcher) and `lock cover` (the
lid) keep a request until a shell has taken it:

1. The command writes `fabric-recover-INSTANCE.*` in the user runtime
   directory, one file per request, before its first call.
2. It repeats the call for six seconds. Only `requested` or `secure` counts as
   taken, and only then does it remove its own file. From there on the shell
   refuses a restart, and any other exit leaves the recovery marker. A shell
   that has accepted a restart answers `unknown`.
3. The start script locks for every file of its compositor instance and
   removes exactly those.
4. ExecStartPost waits until the new shell answers and then takes over files
   written after that check. A request later than this reaches the shell
   directly. The step ends with the shell or after 20 seconds.

Once systemd has given up on the shell there is no next start to wait for.
The request then locks [without a shell](#when-the-shell-gives-up) and its file
stays for the shell that is started later.

### A lock request while the shell hangs

A shell that has run for 30 seconds and gives no answer for three counts as
hung. The command then stops the process (SIGSTOP), so that it cannot lock at
the same moment, has fabric-lock-hold.service cover the session and kills the
shell. systemd starts a new one, which takes the lock over and shows the password
field. Open programs keep running. `fabric-lid close` does the same. The idle
lock belongs to the shell itself and does not work while it hangs.

An exiting shell writes the recovery marker itself, before it replies, for
callers without a file (the idle lock, raw qs). Status 0 of `lock lock` means
that a running shell took the request, not that the screen is covered: use
`lock cover` or `lock state` for that. Status 75 means that no shell took it
and the file is kept. A shell that hangs and recovers later does not read the
file, so ask again. The next start locks for it, even if the reason has
passed. Without HYPRLAND_INSTANCE_SIGNATURE or a writable runtime directory
nothing is kept and the status of the failed call is returned.

## IPC inventory and return values

- Hyprland uses global shortcuts for menu navigation and fabric-ipc for
  media, notification, lock and bar actions. Presenter Cursor uses it too.
- The bar, menu, launcher, Commands, Docker, Files, Obsidian, Translator
  and VM integration use the same command. Capture, pipette, brightness,
  volume, the lid and the clock timer also use it.
- fabric-shell-restart, fabric-sleep, fabric-lock-on-sleep and
  fabric-doctor --session share the Python implementation. fab_ipc keeps
  the last response line and propagates errors. Use fabric-ipc --show to
  list targets. Raw qs remains available to personal scripts.
- A void method can succeed silently. State queries, including lock health,
  require exact replies.
  Status 0 means success, 1 execution failure, 2 usage, 65 missing reply,
  66 invalid reply, 69 no shell, 75 deferred or unconfirmed, 124 deadline
  and 127 command unavailable. Interactive OSD, media, clock and lock
  calls allow 600 ms by default. Other calls allow two seconds.
- Other IPC includes Hyprland dispatch, the compositor's Wayland protocols,
  PAM contexts, D-Bus notifications, logind and UWSM. They have their own
  transports. A stopped notification server keeps notify-send waiting for
  close to a minute or longer. fab_notify and fabric-media-note give up after
  two seconds. Other notify-send callers have no limit of their own, those
  with an action button wait by design. ddcutil may take 30 seconds to
  detect monitors and 10 for one value, so a silent monitor releases the
  brightness lock again. fabric-hyprctl bounds compositor requests to three seconds
  and reloads to five. Callers with their own deadlines use timeout or
  subprocess timeouts directly. Persistent event subscriptions run until
  stopped or disconnected.

## Sleep sequence

[WlSessionLock](https://quickshell.org/docs/v0.3.0/types/Quickshell.Wayland/WlSessionLock/)
distinguishes a request (locked) from compositor acknowledgement (secure).
Use `fabric-ipc lock state` for unlocked, requested, secure, failed or unknown.
An IPC error also means unknown. The compatibility isLocked query represents
a conservative request state. Never use it to authorize sleep.

Menu and launcher call `fabric-sleep suspend`. `fabric-sleep hibernate` exists for
the terminal only: whether a machine comes back depends on its graphics driver, and
with NVIDIA and with AMD graphics it was seen to fail, with the open session lost.
The command checks the watcher, holds a per-user lock (a second request
ends with 75 and sends nothing), requests coverage,
asks for the state every 50 ms until the compositor has confirmed it and
reads the state once more. It does not rely on the confirmation signal, which
is lost when it comes before the subscription.
Only the final secure reply with the authentication guard held allows
systemctl. A shell that gives no answer is replaced first, as for the lock key. The guard
invalidates outstanding password and fingerprint attempts. Resume enables
new attempts. If the watcher disappears, a delayed check requires both
an idle request lock and logind reporting no transition before restoring
input. The check never unlocks the screen. After cancellation the first
input may need to be repeated. If no hibernation target is configured,
`fabric-sleep hibernate` reports only `"command failed"`; afterwards the lock
screen accepts no input for up to 24 seconds. It remains locked.

The separate watcher subscribes to logind's display-session Lock signal
and PrepareForSleep. It holds a [delay inhibitor](https://systemd.io/INHIBITOR_LOCKS/)
and budgets against InhibitDelayMaxUSec. It releases the descriptor after
confirmation and obtains another on resume. It repeats a failed lock request
within the budget, so a shell that is restarting still receives it. On
failure it retains the descriptor and records fabric-sleep-unconfirmed in the
user runtime directory. It announces readiness for the next request only
after the wake has reset the lock's sleep guard. A logind owner change or a
lost bus exits the watcher for a new subscription. Logind refuses a new
descriptor during a transition. A watcher that starts then requests the lock
without one and acquires it on resume. A readiness file that names another
PID than the service's is void.

**External limit.** The lid switch, loginctl, power-management policy and
direct third-party power calls can bypass Fabric's gate. Logind can proceed
at its deadline even with the descriptor open. If the watcher dies the
descriptor closes immediately. External sleep may therefore resume unlocked.
With a hung shell the desktop is open after the wake until the watcher has
[replaced the shell](#a-lock-request-while-the-shell-hangs), a few seconds; then it
is locked. `loginctl lock-session` does the same. With an absent shell it stays open
until one starts, and that one locks only if a recovery marker exists; the external
sleep alone does not create one.
`fabric-doctor --session` reports the unconfirmed sleep as
`fabric-sleep-unconfirmed`. The lid binding requests confirmed lock before
panel power-off. Idle requests a lock independently. Neither overrides
logind. A client observation cannot guarantee physical display output or
survive a compositor failure.

## The shell hangs after a resume on NVIDIA

On NVIDIA GPUs (seen on driver 615.78.08 and 620.85.02 with egl-wayland2), a
resume from suspend can fail inside the driver: the kernel logs
`[drm:__nv_drm_semsurf_wait_fence_work_cb [nvidia_drm]] *ERROR* [nvidia-drm]
[...] Failed to register auto-value-update on pre-wait value for sync FD
semaphore surface`, and the shell's render thread spins in the driver while
the main thread waits on it. After unlocking, the bar, menu, key bindings
and lock screen no longer respond; Hyprland and other clients keep working.
Upstream reports:
[NVIDIA/egl-wayland2#66](https://github.com/NVIDIA/egl-wayland2/issues/66),
[NVIDIA/open-gpu-kernel-modules#1586](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1586),
[omacom/omarchy#19125](https://github.com/omacom/omarchy/issues/19125).

Fabric works around the bug, it does not fix it: `shell/shell.qml` and
`shell/greeter.qml` set `//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1`.
Quickshell applies `DefaultEnv` to the shell process only, after it has saved
the environment it hands to the programs it starts, so applications launched
from the shell keep explicit sync. A value set in the session wins over the
pragma, and only NVIDIA's EGL driver reads the variable, so other GPUs are
unaffected. `tests/nvidia-resume.py` checks the line and these semantics.
Remove the pragma from both files once a driver release fixes the semaphore
bug (see the reports above).

When the shell is hung anyway, the lock key (Super+Shift+L)
[replaces it](#a-lock-request-while-the-shell-hangs). Or recover it from a text
console (Ctrl+Alt+F3) or over SSH, as the session user:

```bash
systemctl --user kill --kill-whom=main -s KILL fabric-shell.service
```

systemd restarts the shell (`Restart=always`). The kill is not a cooperative
exit, so the stop leaves the recovery marker and the new shell locks the
session; the password unlocks as usual (back with Ctrl+Alt+F1). Open programs
keep running. If the unit has instead hit its start limit, use the two
commands in [When the shell gives up](#when-the-shell-gives-up).

## Crashes without a core dump

The shell and the login screen take the password. A copy can stay in their
memory after the unlock, and a core dump is readable by the user. Both run
without core dumps: LimitCORE=0:infinity in fabric-shell.service, `ulimit -c 0`
in fabric-greeter, and Quickshell's crash handler is off in both. When the login
screen crashes, the text greeter asks instead. systemd-coredump still
records the crash (program, signal, time) without a stack trace:
`coredumpctl list` shows `none` under COREFILE, and `coredumpctl info PID` names
no stack. `fabric-crash-watch` shows no notice for a crash of the shell, with or
without a dump: the shell itself displays notices and is not back yet when the
journal entry appears. Crashes of other programs are reported as before.

Programs inherit the shell's soft limit. Run.app raises it to the hard limit
again, so programs from the menu, the launcher and the panels keep their core
dumps. The shell's own short helpers (`fabric-*`, `hyprctl`, `wl-copy`) and
custom plugins that call `uwsm app` themselves do not.

Dumps from before this change are not removed automatically;
systemd-tmpfiles deletes them after two weeks by default. They can hold the
password. To find and remove them:

```bash
coredumpctl list /usr/bin/quickshell
sudo find /var/lib/systemd/coredump -name 'core.qs.*' -o -name 'core.quickshell.*'
sudo find /var/lib/systemd/coredump \( -name 'core.qs.*' -o -name 'core.quickshell.*' \) -delete
```

## Do not restart logind in a running session

`systemctl restart systemd-logind` takes input and graphics away from a running
Hyprland. In the test VM one restart left the session without a keyboard. After
three restarts every screen update failed as well, and no password could be
typed on the lock screen. This happens with and without a lock. Switching
consoles does not help. Fabric only asks logind to reload its configuration
(SIGHUP) during installation and update, and Arch excludes logind from
automatic restarts after package updates.

The way out is from outside the session, over SSH or a text console, as the
session user: `uwsm stop`. Open programs and unsaved work are lost.

## Password prompts after an SSH session

Fabric's polkit agent belongs to the session that logind calls the user's
display session when the shell starts. With an SSH session opened before the
graphical login this is the SSH session. When it ends, programs get no
password dialog any more. The action is refused, nothing is granted. Run
`fabric-shell-restart` in the desktop session, the new shell registers for the
graphical session.

## Triage

1. Run `fabric-doctor --session` as the session user from a trusted terminal.
   It reports unit PIDs, restart counts, monitor counts, state, pending
   markers and failed validators. It omits raw replies, configuration values,
   journal messages and process arguments. IPC failures are reported by numeric
   status, not by error text. Ordinary doctor modes can show private journal
   data. Keep them local.
2. Record the time, whether outputs changed and the state before and after
   wake. With a verified service PID use `ps -L -p PID -o tid,stat,pcpu,wchan`
   for thread scheduling information. Compare the service restart count
   and check for a surviving inhibitor. No debugger runs automatically.
3. When unlocked, `fabric-shell-restart` requests a cooperative exit from
   the current MainPID. It checks the successor by PID and IPC. A pending
   marker in the user's Fabric state survives failure. A request during
   another restart ends with 75 and keeps the marker, too. Retry with
   `fabric-shell-restart --pending` after resolving the cause. The lock
   also requests this on unlock. Do not retry in a loop.
4. For unknown state keep the machine physically protected. Avoid sleep,
   process signals, service stops and compositor unlock overrides. Use a
   trusted TTY or SSH for metadata only. If deeper inspection is essential,
   obtain administrator approval for a local manual debugger session.
   Never upload stacks, core dumps or unfiltered logs. Reproduce in a
   disposable VM before changing recovery policy.
