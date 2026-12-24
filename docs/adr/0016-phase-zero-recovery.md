# ADR 0016 — Preserve choices and gate session transitions

Status: accepted in the test VM for Phase 0; hardware acceptance remains open.

## Ownership and recovery

Keep the existing layering in ADRs 0003, 0010 and 0015. Explicit personal
overrides and host files retain precedence. Read personal JSON through a
shared validator. A missing first-use file takes defaults. Corruption uses
a validated snapshot or withholds optional contributions. Refuse writes to
damaged or linked originals. See [configuration recovery](../config-safety.md).

For ADRs 0012 and 0013 move the evidence of previous package offers and
removal intent to protected machine state. Personal records cannot authorize
an install for everyone. The migration prefers a missing default over
undoing a possible removal. New core extractions retain one-time delivery
where machine history establishes eligibility. Keep archive downloads
separate. No new distribution tiers or general delivery policy are decided
here. See [delivery](../delivery-safety.md). Setup follows the original-copy
rule of ADR 0007 with [versioned recovery copies](../backup-safety.md).

## Session boundary

A supervised shell owns transient helpers. Applications start through UWSM
outside its control group. An IPC timeout leaves the running process alone.
Only an unlocked shell can accept a cooperative replacement. An unexpected
exit causes a conservative attempt to lock on recovery. A controlled sleep
requires compositor confirmation before submitting the power request.

| Choice | Failure and recovery | Integration and cost |
|---|---|---|
| Integrated Quickshell with supervision | A plugin stall can stall authentication. Sleep requests fail closed. After a crash the compositor must retain the lock and accept a replacement. | Existing design, local PAM and fingerprint stacks, no extra Qt process. Least duplicated state and maintenance. |
| Separate Quickshell instance | Isolates shell stalls and crashes. Still depends on a working Wayland session. Requires reliable ownership handover, single-instance policy and separate recovery. | Another Qt engine and surfaces increase memory. Existing QML, PAM and fingerprint can be adapted. Theme, idle and wake state need coordination. |
| External locker, e.g. hyprlock | Independent of the shell. Cannot safely compete with an existing or unknown lock owner. Needs its own confirmation and recovery protocol. | Adds a package and separate UI and configuration. PAM and fingerprint behaviour require separate testing. An on-demand process costs memory only while active. |

All three rely on the compositor to protect outputs and handle client death.
None can repair a broken compositor. Resource comparisons are qualitative.
Keep the integrated design for controlled trials. If VM recovery exposes
a session or cannot restore authentication, stop release and revisit
isolation. A mandatory locker dependency or changed authentication flow
requires a separate decision.

## Acceptance

The integrated design passed the Phase 0 VM acceptance through chunk 09b on
candidate `6b1450a059d74dcbe3be8e2636894b09c9c6c849`. The remaining session
limits are documented in [session safety](../session-safety.md); accepting
them is not a claim that external sleep always resumes locked.

Real-hardware acceptance is still open: fingerprint reader and key, S3
suspend, physical lid on battery, mains and dock, real GPU resume, several
outputs including removal of the focused output while locked, dock and
undock during sleep, hibernate with encrypted swap, and wake by RTC. VM frame
checks do not prove what a physical panel displays.
