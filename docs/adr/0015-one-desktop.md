# ADR 0015 — One Fabric desktop, personal choices that survive updates

Status: accepted (2026-12-19). Extends ADRs 0003, 0004 and 0010.

## Decision

Fabric offers one cohesive desktop on Arch. Users can try a working layout,
see available features in context and make informed choices. The installer
never asks them to guess which edition fits their workflow.

- Keep packaging modular. Package boundaries, plugin tiers and tools for
  testing a bare core are implementation details. The first session should
  already work and look intentional before the user makes any choices.
- Show what a feature does, what can be turned off and what needs setup in
  the first session. Use the same settings and plugin actions available
  later. A returning user can change their mind without reinstalling.
- Showing a capability does not require installing every provider or
  starting its services. Explain extra dependencies and system-wide
  effects before applying them. Keep the existing desktop usable.
- Separate a machine's installed packages from each user's enabled features,
  provider choices and overrides. Disabling a feature is a personal choice.
  Removing a shared package is a separate system operation.
- Ship improvements as defaults. Preserve explicit choices, custom bindings,
  layouts and user forks. An update must never silently discard an override
  or reactivate a feature the user disabled. Surface incompatibilities and
  preserve the original files for recovery.

## Verification

A new feature needs a working default or a clear setup path, a way to turn
it off and a test that updates preserve the choice. Review automatic delivery
under ADR 0012 against both existing and new users. A cached archive alone
does not enable a feature (ADR 0013).

The plugin adoption test exercises two user configurations against the same
updated package. Session coexistence, first-run guidance and end-to-end
upgrade checks remain release work for 1.0.
