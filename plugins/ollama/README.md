# Ollama models

Local language models with [Ollama](https://ollama.com), an add-on.
*Menu › Toolbox › Local AI › Ollama models* is there on every system: while
the plugin is missing its one row *Install* runs `fabric-plugin act on
ollama`.

| Row | What it does |
|---|---|
| Set up | (until Ollama answers) in a terminal: installs Ollama in the build for this machine — `ollama-cuda` with an NVIDIA card, `ollama-rocm` with an AMD card of more than 4 GB, else `ollama` for the processor — and enables `ollama.service` |
| Installed | the models here with size and date; Enter: **Chat** (`ollama run` in a terminal) or **Remove** |
| Install a model | a choice for a start, each with its download size from the Ollama registry and how it fits: GPU ★★★, CPU ★ (the processor, slow), too big; ✓ when installed |
| Another model | a prompt for any model of the library by name (`qwen3:14b`); the preview checks it in the registry and rates it |
| What the rating sees | GPU, its memory, RAM, the Ollama build |

The rating: a model needs about its download size plus a fifth in memory.
It fits the GPU when that is within the card's own memory; otherwise the
processor, when it is within 70 % of the RAM (a GPU in the processor shares
the RAM, so it counts as the processor). Downloads check the free disk
first. Sizes are cached for a week in `~/.cache/fabric/ollama-sizes`.

The launcher has *Ollama: chat* (`Ollama: chat qwen3:8b`, the installed
models offered while typing). Everything is `bin/fabric-ollama`; Ollama
listens on `127.0.0.1:11434` (or `OLLAMA_HOST`).
