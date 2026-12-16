# Fabric OS :: ~/.local/bin on PATH for every login shell (/etc/profile reads
# this). The menu runs its actions through `bash -lc`; Arch's ~/.bashrc returns
# for non-interactive shells before the line that loads Fabric's bashrc, so a
# menu action that lives in ~/.local/bin (a user's own script) was not found.
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) [ -n "$HOME" ] && PATH="$HOME/.local/bin:$PATH" ;;
esac
export PATH
