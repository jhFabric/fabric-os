# Agents

Left-click the bar icon to open the panel. The active provider stands between
two arrows that cycle through Claude Code (default), Codex and Mistral Vibe;
Left and Right cycle the same way, and Tab moves on to the next widget's
panel like in every other panel. The choice is stored in
`~/.config/fabric/agent-provider`. Switching leaves open terminals alone.

Use the folder to browse sessions, the terminal to continue the latest
session, or **+** to start a new one. Right-clicking the bar icon also opens
the session browser. Install each CLI you want to use separately. Every
provider opens in its own workspace under `~/Agents/`.

- **Claude Code** (`claude-code`, AUR) uses `fabric-claude`, which opens
  `~/Agents/Claude` for every new terminal window. The session browser runs
  `claude agents`.
- **Codex** (`openai-codex`) opens in `~/Agents/Codex`. The launcher
  `fabric-codex` accepts `--resume` for the picker and `--continue` for the
  latest session.
- **Mistral Vibe** (`mistral-vibe`, a uv tool) opens in `~/Agents/Mistral`.
  The launcher `fabric-vibe` accepts `--resume` for the picker and
  `--continue` for the latest session. Vibe reports no usage limits, so the
  panel shows no bars for it.

While the panel is open, Tab moves to the next widget's panel. The bottom-left
legend shows the shortcuts. Arrow keys move the cursor and Enter activates a
control.

The bars show the percentage **used** and time until reset. The first
limit colours the icon at 80% and 95%. The selected provider refreshes
every five minutes. Middle-click requests a refresh.
Claude also shows today's local prompt count. Codex reports the ChatGPT
account's available windows through the CLI's
[app server](https://developers.openai.com/codex/app-server/)
(`account/rateLimits/read`). An unavailable limit is distinct from 0% used.

The OpenAI mark and the Mistral pixel grid are centred at 90% of their
original size in both icon boxes and recoloured to the theme foreground.
