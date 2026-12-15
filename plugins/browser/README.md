# Browser

The plugin brings Firefox and nothing else: Fabric OS's own browser
handling stays in the core. `fabric-browser` (META+SHIFT+RETURN) opens the
default browser chosen in Menu › Setup › Defaults, and
`/usr/share/applications/hyprland-mimeapps.list` makes Firefox the default
for web links and HTML until the user picks another. Firefox follows the
colour theme through a theme hook when a profile installs one.

Without this plugin the core still runs: `fabric-browser` says that no
browser is installed, and the `webapps` plugin, which runs its web apps in
Firefox, is removed along with it.
