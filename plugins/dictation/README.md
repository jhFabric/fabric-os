# Dictation

Dictation with [Voxtype](https://voxtype.io) (MIT, `voxtype-bin` from the
AUR): hold META+SHIFT+D (or META+D) and talk, let go and the text is typed
into the focused window; the launcher command *Voxtype Speech to Phrase*
starts and stops a longer recording. Voxtype runs as its own user service (`voxtype.service`) with the model in memory; the
speech never leaves the machine. The plugin adds one setting to that service
(`voxtype.service.d/fabric-memory.conf`): Voxtype's display then keeps less memory.

## Menu › Toolbox › Local AI › Dictation

| Row | What it does |
|---|---|
| Set up | (while Voxtype is missing) installs `voxtype-bin` through `fabric-yay`, switches Voxtype to the GPU when there is one, shows the rated models, downloads the chosen one (Enter takes the recommended) and enables the service |
| Model | the models, rated for this machine; Enter downloads one if needed, makes it Voxtype's model and restarts the service |
| Language | the language you dictate in (Voxtype's `whisper.language`; Automatic detects it) |
| GPU acceleration | Voxtype on the GPU (Vulkan) or the processor, ticked while on the GPU (`voxtype setup gpu`, asks for sudo) |
| Models and hardware | the rating table with what it is based on |
| Check | `voxtype doctor` |

The launcher has *Voxtype Speech to Phrase* (alias *Diktierfunktion*),
*Dictation: set up* and *Dictation: models* (the rating table). A press of the key before the setup says where to set it up.

## The rating

`fabric-dictation table` estimates the seconds Voxtype needs for 10 s of
speech on this machine: ★★★ up to 1 s, ★★ up to 3 s, ★ up to 8 s, ✗
slower. *Recommended* is the best model for the dictation language that
rates ★★ or better. The estimate scales these measurements (12.6 s of
German, model loading included, so the running service is a little
faster), 2026-12-15, Voxtype 1.3.2:

| Model | RTX 4070 SUPER (Vulkan) | Radeon 840M (Vulkan) | Ryzen 7 7700X | Ryzen AI 5 340, laptop | Text |
|---|---|---|---|---|---|
| Whisper base | 0.3 s | 0.6 s | 0.9 s | 2.1 s | many mistakes in German |
| Whisper small | 0.4 s | 1.3 s | 3.0 s | 6.6 s | good |
| Whisper medium | 0.8 s | 3.3 s | 9.3 s | 20.3 s | good |
| Whisper large-v3-turbo | 0.6 s | 3.4 s | 14.4 s | 33.4 s | without mistakes |
| Parakeet v3 (Q8) | 2.0 s | 1.4 s | 0.5 s | 1.5 s | good, one word missing |

Whisper large-v3 was not measured (estimated at twice large-v3-turbo on a
GPU). How the machine is placed:

- **A separate GPU** (NVIDIA, or AMD with more than 4 GB of its own
  memory): the RTX 4070 SUPER column, slower in proportion to memory below
  12 GB; a model bigger than the GPU memory counts on the processor.
- **A GPU in the processor** (AMD with up to 4 GB, Intel): the Radeon 840M
  column.
- **The processor alone** (or GPU acceleration off): the Ryzen 7 7700X
  column times 8 / score, the score being cores × 1 with AVX-512 (0.8 with
  AVX2, 0.4 without), halved on a laptop. It put the Ryzen AI 5 340 within
  20 % of what was measured there.

Parakeet v3 knows 25 European languages and finds the language itself; for
another dictation language it is marked and never recommended. A model
that needs more than half the memory is never recommended.

## Files

- Voxtype's config: `~/.config/voxtype/config.toml`, written through the
  link when a profile (such as Fabric-Userspace-Jonas) links it.
- Models: `~/.local/share/voxtype/models/` (Voxtype's own; removing the
  plugin keeps them).
