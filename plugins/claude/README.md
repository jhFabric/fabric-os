# Agents

Left-click the bar icon to choose Claude Code (default) or Codex. The choice
is stored in `~/.config/fabric/agent-provider`. Switching leaves open terminals
alone. Existing layouts keep the widget ID `claude`.

Use the folder to browse sessions, the terminal to continue the latest
session, or **+** to start a new one. Right-clicking the bar icon also opens
the session browser. Install each CLI you want to use separately.

- **Codex** (`openai-codex`) opens in `~/Codex`. The launcher `fabric-codex`
  accepts `--resume` for the picker and `--continue` for the latest session.
- **Claude Code** (`claude-code`, AUR) uses `fabric-claude`, which opens
  `~/Claude` for every new terminal window. The session browser runs `claude agents`.

With Claude selected, the panel shows today's local prompt count and usage
limits from Anthropic. The icon turns orange at 80% and red at 95% of the
five-hour limit. Middle-click refreshes usage. Selecting Codex stops periodic
Claude checks and hides Claude usage.
