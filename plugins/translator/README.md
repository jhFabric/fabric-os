# Translator

An offline translator card, words to sentences (WikDict, OPUS-MT through
CTranslate2), German ⇄ English and more pairs in its From/To tabs. The app
lives in its own repository, `jhFabric/fabric-translator`, and also runs
without Fabric OS; this plugin is how Fabric OS offers it.

*Menu › Toolbox › Translator*:

- **Open** — `fabric-translator`, once it is installed.
- **Install or update** — `fabric-feature install translator` clones the
  repository into `~/.local/share/fabric/sources/` (pulls it when it is
  there) and runs its `install.sh`, which installs per user into
  `~/.local/share/fabric-translator/`. Ticked while installed.
- **Remove** — runs the installed app's `install.sh --uninstall`;
  downloaded languages stay.

Launcher commands: **Translator** (opens it, while installed) and
**Translator: install or update**. Fabric OS binds no key; a profile can
(Fabric-Userspace-Jonas: META+SHIFT+T).
