# Basics

The commands you need most in a terminal, and the keys that make it quick.

| Command | What it does |
|---|---|
| `pwd`, `cd dir`, `cd -`, `cd` | Where am I / go there / back / home |
| `z part` | Jump to a folder you visited before whose path contains *part* (zoxide) |
| `ls`, `ll`, `la`, `lt` | List: short / long / with hidden files / as a tree (eza) |
| `cp -r a b`, `mv a b`, `mkdir -p d` | Copy, move or rename, create folders |
| `gio trash file` | Move to the bin (recoverable), unlike `rm` |
| `less file`, `head`, `tail -f` | Read a file / its start / follow it as it grows |
| `grep -rn word dir` | Find text in files |
| `find dir -name '*.pdf'` | Find files by name |
| `cmd1 \| cmd2` | Pass one command's output to the next |
| `cmd > file`, `>> file` | Write output to a file / append to it |
| `man cmd`, `cmd --help` | Help for a command |

## Keys in the terminal

| Key | What it does |
|---|---|
| TAB | Complete a command, a path or an option |
| CTRL+R | Search the history (fzf) |
| CTRL+T | Pick a file and insert its path (fzf) |
| CTRL+C | Stop the running command |
| CTRL+D | End the input; in an empty line, close the shell |
| META+C / META+V | Copy / paste, as everywhere in Fabric OS |

Reference: <https://www.gnu.org/software/bash/manual/>,
<https://wiki.archlinux.org/title/Bash>.
