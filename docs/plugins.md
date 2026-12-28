# Plugins

A plugin is a folder with a `plugin.json`. It can add bar widgets, menu rows,
launcher commands, keys, settings, indicators and background services. What is
core, a core plugin or an add-on is decided in ADR 0010.

| Place | Whose |
|---|---|
| `/usr/share/fabric/plugins/ID` | packages, `fabric-plugin-ID` |
| `~/.local/share/fabric/plugins/ID` | yours; hides a packaged one with the same ID |

## Your own

```bash
fabric-plugin new hello      # a working skeleton
fabric-plugin fork weather   # or a copy of a packaged one
fabric-plugin list           # is it read, is it on
```

Both are also in Menu › Setup › Plugins. Changed QML shows after
`fabric-shell-restart`, changed keys after `fabric-plugin hypr --reload`.

## plugin.json

Every key with its meaning is in the help of
[`fabric-plugin`](commands.md#fabric-plugin). Fabric's own plugins are also
checked against `pkg/fabric-plugin/plugin.schema.json` in the repository. Needed
are `id` (like the folder), `name`, `version` and `api`.

- `api` is the plugin API it was made for, now 1. A plugin for another API is
  listed but not loaded, and pacman refuses its package: `fabric-os` provides
  `fabric-plugin-api=1`.
- An unknown key is reported by `fabric-config check` and ignored.
- A plugin with a broken manifest is left out; the others go on.
- `requires` names plugins it needs. Switching those off switches it off, too.

## What a plugin may use

- **Shell:** the types a packaged plugin imports (`qs`, `qs.components`), its own
  settings through `Features.values`, and an `IpcHandler` with a target of its own.
  Everything else in the shell can change without a new API number.
- **Commands:** every `fabric-*` command ([commands](commands.md)).
- **Roles:** a plugin can fill `text-editor`, `markdown-viewer` or
  `image-annotator`. Ask for it with `fabric-plugin role ROLE`; do not name the
  plugin that fills it.

A plugin runs with your rights inside the shell. It is not sandboxed: one that
blocks can stop the bar and the menu ([configuration](config-safety.md#boundaries)).
