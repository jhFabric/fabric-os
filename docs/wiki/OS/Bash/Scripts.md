# Scripts

A script is a text file of commands. Put it into `~/.local/bin/`, which is
on the PATH, and make it executable; then it runs by its name like any
command, from the terminal, a key or a menu row.

```bash
#!/usr/bin/env bash
# backup-notes: copy my notes to the USB stick.
set -euo pipefail          # stop at the first error or unset variable

src=~/Notes
dst=/run/media/$USER/STICK/notes
[[ -d $dst ]] || { echo "Stick not mounted"; exit 1; }
rsync -a --delete "$src/" "$dst/"
notify-send "Backup" "Notes copied"
```

```bash
chmod +x ~/.local/bin/backup-notes
```

## Rules of thumb

- Quote variables: `"$file"`, so names with spaces survive.
- `[[ … ]]` for tests, `$(cmd)` for a command's output.
- `set -euo pipefail` at the top makes errors stop the script instead of
  running on.
- `shellcheck script` finds the common mistakes
  (<https://www.shellcheck.net/>).
- Fabric's own commands in `/usr/bin/fabric-*` are bash scripts with a
  comment header: good examples to read.

To run a script from a key, bind it in `~/.config/fabric/hypr/user.lua`:
`hl.bind("SUPER + SHIFT + F12", hl.dsp.exec_cmd("backup-notes"), { description = "Backup notes" })`.

Reference: <https://www.gnu.org/software/bash/manual/>,
<https://mywiki.wooledge.org/BashGuide>.
