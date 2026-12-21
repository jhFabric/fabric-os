# Agents

Left-click the bar icon to choose Claude Code (default) or Codex. The choice
is stored in `~/.config/fabric/agent-provider`. Switching leaves open terminals
alone.

Use the folder to browse sessions, the terminal to continue the latest
session, or **+** to start a new one. Right-clicking the bar icon also opens
the session browser. Install each CLI you want to use separately. Every
provider opens in its own workspace under `~/Agents/`.

- **Codex** (`openai-codex`) opens in `~/Agents/Codex`. The launcher `fabric-codex`
  accepts `--resume` for the picker and `--continue` for the latest session.
- **Claude Code** (`claude-code`, AUR) uses `fabric-claude`, which opens
  `~/Agents/Claude` for every new terminal window. The session browser runs `claude agents`.

While the panel is open, Tab and Shift+Tab select the next and previous
provider. Ctrl+Tab moves to the next panel. The bottom-left legend shows
the shortcuts. Arrow keys move the cursor and Enter activates a control.

The bars show the percentage **used** and time until reset. The first
limit colours the icon at 80% and 95%. The selected provider refreshes
every five minutes. Middle-click requests a refresh.
Claude also shows today's local prompt count. Codex reports the ChatGPT
account's available windows through the CLI's
[app server](https://developers.openai.com/codex/app-server/)
(`account/rateLimits/read`). An unavailable limit is distinct from 0% used.

The OpenAI mark is centred at 90% of its original size in both icon boxes.
