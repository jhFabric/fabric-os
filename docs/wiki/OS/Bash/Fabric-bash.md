# Fabric's bash

`/usr/share/fabric/bash/bashrc` holds Fabric's defaults; one line in your
`~/.bashrc` loads it (`fabric-user-init` adds that line once). It sets:

- **History:** 32768 lines, appended (not overwritten) when a terminal
  closes, without duplicates or lines that start with a space.
- **Completion** for commands and their options (bash-completion).
- **eza** for `ls` (`ll`, `la`, `lt`), with folders first and git state.
- **zoxide** (`z`) for jumping to folders, **fzf** for CTRL+R and CTRL+T.
- **starship** as the prompt: folder, git branch, the exit code of a failed
  command.
- `~/.local/bin` on the PATH, for your own commands.

## Your own settings

Put them in `~/.bashrc` after Fabric's line, or in
`~/.config/bash/user.bash`, which Fabric's file loads last. Fabric never
writes either; a package update changes only its own file.

```bash
# ~/.config/bash/user.bash
alias gs='git status'
export EDITOR=nvim
```

The prompt is configured in `~/.config/starship.toml`
(<https://starship.rs/config/>).

Reference: <https://github.com/eza-community/eza>,
<https://github.com/ajeetdsouza/zoxide>, <https://github.com/junegunn/fzf>,
<https://starship.rs/>.
