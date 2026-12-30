# Audio

- `*.wav`: original synthesis by `tools/gen_audio.py` (needs numpy). No third-party samples. Re-run it to
  regenerate; see `INDEX.md` for every file's purpose and measurements.
- `streams/*.tres`: round-robin (no immediate repeat) sets, also written by the generator.
- `music/menu.ogg`, `music/match.ogg`: copies of `menu_intro_music.ogg` and `level_music.ogg` from Godot's
  third-person-shooter demo. Music (c) 2018 Christian Fernando Perucchi, CC-BY 3.0
  <https://creativecommons.org/licenses/by/3.0/> (see `demo/LICENSE.md`).

Playback: gameplay sounds go through `Fx.play_at` / `Fx.play_flat` (pools in `game/audio/world_audio.gd`),
per-character triggers are in `game/audio/character_audio.gd`, menus, stingers and music use the `Audio`
autoload, and the arena bed is `game/audio/arena_ambience.tscn`. The rooftop map loops `ambience_city.wav` (hum, wind, distant traffic) itself.
