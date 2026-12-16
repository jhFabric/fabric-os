# Translator

An offline translator: a card that drops over the desktop with the keyboard
already in the input field, translates while you type, and is gone again
with Escape. It is part of Fabric's shell, an overlay of this plugin
(`"overlays"` in `plugin.json`), and uses the shell's own parts: `Theme`,
the function bar (`components/FunctionBar.qml`) and the legend
(`osd/Legend.qml`).

```
┌ 󰗊 Deutsch → English ┐┌ ⇄ English → Deutsch ┐┌ From ┐┌ To ┐
│ ┌──────────────────────────────────────┐ │
│ │ Das ist nicht mein Bier.       24/250│ │   input, focused on open
│ └──────────────────────────────────────┘ │
│ ┌──────────────────────────────────────┐ │
│ │ This is not my beer.                 │ │   output
│ │ 1/4 · model                ←  󰑓  󰆏  │ │   back · cycle · copy
│ └──────────────────────────────────────┘ │
└──────────────────────────────────────────┘
```

## Use

A command and a hotkey, no menu rows (Jonas, 2026-12-16):

- **META+SHIFT+T** or the launcher command **Translator** — opens and
  closes the card (`fabric-translator`, `hypr.lua`), once it is set up.
- Launcher command **Translator: set up** — `fabric-translator setup`:
  this user's Python environment (CTranslate2 and sentencepiece, which are
  not in Arch's repositories) in `~/.local/share/fabric-translator/venv`
  and, the first time, German ⇄ English. Run it again to update the
  environment.
- `fabric-translator uninstall` in a terminal removes the environment;
  downloaded languages stay.

The legend at the bottom left of the screen names the keys of the current
tab:

| Key | Legend | |
|---|---|---|
| Escape | Close / Back | closes, or back to the translate tab from From/To |
| Tab / Shift+Tab | Cycle | next / previous tab of the function bar |
| Enter | Copy / Select | copies the translation and closes; in From/To chooses the language |
| Ctrl+S | Swap | switches between the two directions |
| Ctrl+N / Ctrl+P | Next / Back | next / previous alternative, while there are several |

Typing translates live (up to 250 characters); Shift+Enter is a new line.

The function bar has four tabs: language 1 → language 2, the same pair the
other way round (switching between the two moves the last translation into
the input), **From** and **To** (a search over the languages; ✓ marks
those ready for the other side, a download mark those that are not —
choosing one offers the download).

## How it translates

Everything runs locally once a pair is installed.

- **Words and set phrases** come from [WikDict](https://www.wikdict.com/)
  (Wiktionary data, CC BY-SA), ranked; the cycle button walks through the
  alternatives ("Bank" → bank, bench, …; "ins Gras beißen" → bite the dust,
  kick the bucket).
- **Inflected forms** map to their lemma first ("lief" → laufen, "Häuser" →
  Haus) from WikDict's form tables; English, which WikDict has no forms for,
  uses built-in rules and a table of irregular verbs and plurals.
- **Typos** in a single word are corrected against the dictionary's
  headwords (trigram index, edit distance 1–2, first letter kept): "Did you
  mean: Schmetterling".
- **Sentences** (and anything the dictionary lacks) go through an OPUS-MT
  model from the [Argos Translate](https://www.argosopentech.com/) index, run
  by CTranslate2 (int8, CPU): tens of milliseconds per sentence after a
  ~0.3 s first load. Beam search returns several ranked alternatives, which
  the cycle button walks through. Pairs without a direct model pivot through
  English. Deterministic: the same input always gives the same output.

The backend (`translator.py serve`) is started the first time the card
opens and quits by itself after 15 idle minutes.

Disk use: about 150 MB per model, 10–20 MB per dictionary, up to 100 MB per
language's word forms (a one-time download of up to 1.2 GB that is reduced
to that). German ⇄ English is about 600 MB in all, the Python environment
included.

From a terminal:

```bash
fabric-translator translate de en "Kannst du mir helfen?"
fabric-translator install it en
fabric-translator langs
```

## Files

| Path | |
|---|---|
| `Translator.qml` | the card: IPC `translator` (toggle, open, hide), function bar, input, output, buttons, keys, legend |
| `LangPicker.qml` | the From/To language search |
| `translator.py` | dictionary, word forms, typo correction, MT, pair installer |
| `bin/fabric-translator` | toggles the card; set up, remove; the backend's commands |
| `hypr.lua` | META+SHIFT+T |

Data: `~/.local/share/fabric-translator/` (environment, models,
dictionaries, word forms). Config: `~/.config/fabric-translator/config.json`
(the last pair).

The translator was its own repository (`jhFabric/fabric-translator`) until
2026-12-16; its history is part of this repository's since. An earlier
standalone install in the home folder is moved aside by `fabric-user-init`
(the languages and the environment are kept).
