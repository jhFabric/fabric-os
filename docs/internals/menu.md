# Menu and launcher

The main menu and the launcher share one card in the shell
(`shell/menu/Menu.qml`) but are two tools: the menu's search finds menu rows
only, the launcher (tapping META, or Apps › Launcher) finds apps, commands and
files, and Escape closes it instead of going back into the menu. The menu's top
level is **Apps · Setup · Toolbox · Knowledge · Update · On/Off**; old paths in
key bindings and users' menu.json files (`tools`, `system`, `wiki`,
`setup.cosmetics` …) are translated to the new ones. `when` and `checked`
conditions run in parallel in one bash call per open.

A `list` row prints its entries as tab-separated fields; besides the action on
Enter it can carry a second action on Del (`del`) and open a menu of its own
per entry (`open`). The keys of the row under the cursor are named in the
legend. Setup › Plugins builds on that: Fabric-Core, Fabric-Extra and User
plugins as lists (`fabric-plugin rows`), Enter switches on or installs, Del
switches off and then uninstalls (`fabric-plugin act`), each with warnings
about the plugins that go along and the password. Enter on a plugin that is on
and has a `setupMenu` opens that menu (its settings, then *Details*); such a
menu also has a path, `setup.plugins.<core|extra|own>.<id>`, so Nautilus's
*Search Settings* opens `setup.plugins.core.files`. Setup › Accounts activates
an account by installing its software and starting the provider's own login
(`fabric-account`); Fabric keeps no credentials.

**Favourites in pickers**: a panel that offers a choice without a search field
— the Obsidian vault picker, the WireGuard tunnels — marks the row under the
cursor with `f` as its favourite (★); the next time it opens, that row is
preselected, so Enter is enough. The shared `components/Popup.qml` does it
(`favourites: "<picker>"`, `favKey` per row, `preselect()`), stored per picker
in `~/.local/state/fabric/favourites.json` by `shell/Favourites.qml`. Menus
with a search field are not affected.

## Opening the menu

Keys open the menu through Hyprland global shortcuts: the shell registers
`fabric:menu-<path>` (root, apps, onoff, clipboard, displays, emoji,
keybindings) and `hyprland.lua` binds them with `fabric.menu_key(path)`
(`hl.dsp.global`); `qs ipc call menu` stays for scripts. A key bound on release
(tapping META) sends only one event, so the first of pressed and released
counts. Measured on a laptop, the card shows 25–35 ms after a key (about 55 ms
through `qs ipc`, whose client process alone takes 30 ms); the rows take 0–6 ms
per key, so the ranking lives in QML without a backend, and the launcher stays
in the shell process. Two things keep it there: the `when`/`checked` conditions
start 50 ms after the card opens (the launcher asks only its commands' ones),
because a burst of shells at the moment of opening delayed the window by 40–90
ms; and the apps' icons are looked up once a few seconds after the shell
starts, which took the first launcher of a session from about 290 ms to the
same 55 ms.

## Launcher

The launcher has two tabs, each its own search pool with its own ranking :
**Runner** — apps, launcher commands and the calculator — and **Files**; Tab
switches; the legend names the keys. The calculator is `shell/menu/Calc.js`,
run in the shell on every keystroke: a simple formula with exactly one result
(`+ - * / ^`, brackets, `%` with `of`/`von` and `100 - 10% = 90`, decimal
comma, pi, e, sqrt, ln, log …) shows as the Runner's first row, and Enter
copies it, as KRunner does; units and equations are left to Qalculate!
(calculator plugin). Files come from `fabric-files` (`fd` in the home folder,
never following symlinks, and GTK's `recently-used.xbel`; paths on network
shares are never checked, so a share that is away cannot hang it). Each ranking
(`shell/menu/Ranking.qml`; `~/.local/state/fabric/launcher-runner.json` and
`launcher-files.json`) counts picks, never time: a pick raises the row and the
text typed before it; the row ranked first loses 15 % per pass only after five
passes in a row, down to 1; scores stop at 50; gone apps, commands and files
are dropped; rows of the same rank go by name, apps and commands alike. Files
recently used start with a small score (0.75 for the newest, falling along
`fabric-files recent 30`), so they lead before they were ever picked.

## Knowledge

Menu › Knowledge (the former Menu › Wiki) has three fixed entries. **Hardware**
opens the machine's parts as one Markdown page written by `fabric-hardware`, a
Python script that reads `/sys`, `/proc`, `lspci`, `lsusb`, `lsblk` and, as
root, `dmidecode`, and leaves out serial numbers, MAC addresses and UUIDs.
`fabric-hardware.service` (a oneshot, enabled by `fabric-setup`) writes it to
`/var/lib/fabric/hardware.md` at every boot; without the unit, or when that
file is older than the current boot, `fabric-wiki open hardware` writes a fresh
copy to `~/.cache/fabric/` instead, without the RAM modules. **OS** lists the
pages of `docs/wiki/OS/` in the repository, installed to
`/usr/share/doc/fabric-os/wiki/OS`: Fabric OS itself, then Arch, Hyprland,
Quickshell and Bash, written in Fabric's own words with links to the public
sources (the ArchWiki is GFDL, so nothing is copied). Its `Fabric-Plugins/`
folder (*Core*, *Add-Ons*, *Third-Party*) is generated at build time by
`docs/wiki/gen-plugin-pages.py` from each `plugin.json` (its `package` block
included) and each plugin's `README.md`, so the pages follow the code.
**Philosophy** is `docs/wiki/Philosophy/`, the text of the maintainer.
`fabric-wiki list SECTION` prints the menu rows and `fabric-wiki open PAGE`
shows a page read only with `fabric-pad --view` (the `editor` plugin), or with
`fabric-edit` when Pad is not installed. List rows carry no detail text,
because a long detail pushes the label out of the menu row.

The personal wiki tracks plugin integration separately from the packaged pages.
