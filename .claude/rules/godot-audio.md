---
paths:
  - "**/audio/**"
  - "**/*music*"
  - "**/*sound*"
  - "**/*.gd"
---

# Godot 4 Audio & Music Architecture Rules

## Core Philosophy
Treat music as a state-driven gameplay system—not a static background loop. Every audio implementation must account for pacing, spatial awareness, dynamic headroom, and clean transitions using native Godot 4 audio tools.

## 1. Adaptive Playback & Godot 4 Nodes
- **Centralized Autoload (`AudioManager`):** Never attach one-off `AudioStreamPlayer` nodes directly to level scenes for background music. Route all non-diegetic music through a global `AudioManager` autoload driven by game states (e.g., `EXPLORE`, `TENSION`, `STORM_WARNING`, `SAFE_HUB`, `SILENCE`).
- **Vertical Layering (`AudioStreamSynchronized`):** 
  - Prefer `AudioStreamSynchronized` (Godot 4.3+) inside a single `AudioStreamPlayer` for multi-stem tracks (*Base/Pad*, *Pulse/Percussion*, *Lead/Tension*) so stems stay sample-accurate in sync.
  - Fade individual stream volumes smoothly via `create_tween()` using `linear_to_db()` / `db_to_linear()` (never step volume abruptly).
- **Horizontal Transitions:** 
  - When switching between distinct tracks, use a dual-player crossfade rig (`music_player_a` and `music_player_b`) with a `1.5s–3.0s` exponential dB crossfade (`Tween.TRANS_SINE` or `Tween.TRANS_QUAD`), or beat/bar quantization if BPM metadata is defined.
- **Anti-Fatigue Looping:** Never loop high-intensity melodic hooks indefinitely. Build rest intervals, ambient bed fallbacks, or stem drop-outs into prolonged exploration states.

## 2. AudioServer Bus Topology & Dynamic Ducking
- **Mandatory Bus Layout:** Route all players to explicit buses in `default_bus_layout.tres` (`Master` -> `Music`, `SFX`, `Ambience`, `UI`, `Dialogue`)—never leave `bus = &"Master"` on gameplay audio.
- **Dynamic Ducking & Filtering:**
  - When opening UI menus, terminals, or dialogue, tween the `Music` bus volume down (`-5dB` to `-8dB`) or enable an `AudioEffectLowPassFilter` (`cutoff_hz` tweened from `20000.0` down to `900.0`) via `AudioServer.get_bus_effect()`.
  - Keep `process_mode = Node.PROCESS_MODE_ALWAYS` on `AudioManager` so music transitions and UI ducking work smoothly while `get_tree().paused = true`.
- **Silence as a Mechanic:** Explicitly support a `SILENCE` state. Fade out music after major reveals, inside safe hubs, or during high-focus scavenging so environmental `Ambience` carries the scene.

## 3. Diegetic vs. Non-Diegetic Separation
- **Diegetic Emitters:** Use `AudioStreamPlayer3D` (or `2D`) routed to the `Ambience` or `SFX` bus with proper `max_distance`, `attenuation_model`, and `area_mask` for in-world radios, ship consoles, or environmental sound sources.
- **Proximity Crossfade:** When the player interacts closely with a diegetic music source, smoothly duck or fade out the non-diegetic `Music` bus so the two scores do not clash harmonically.

## 4. GDScript & Asset Constraints
- **Signal-Driven Decoupling:** Trigger music state changes via global signals (`SignalBus.storm_approaching.connect(...)` or `GameState.state_changed`) rather than tight coupling inside player, hazard, or enemy scripts.
- **Godot Import & Format Hygiene:** 
  - Store loopable music as `.ogg` (Ogg Vorbis) with `loop = true` and clean loop offsets in `.import` settings; store short, low-latency SFX as `.wav`.
  - Maintain a `MUSIC_MANIFEST.md` (or custom `MusicTrackResource` `.tres` files) tracking track IDs, BPM, stem count, loop points, and streamer-safe licensing status.
- **Clean Scaffolding:** If `.ogg` audio files do not exist yet, scaffold `AudioManager.gd`, bus effect helpers, state enums, and tweened crossfade logic cleanly with clear `TODO` comments rather than referencing broken `res://` paths.
