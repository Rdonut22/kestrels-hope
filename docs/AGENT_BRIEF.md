# Kestrel's Hope: brief for an agent

What the game is, where it stands, and how to work on it without breaking things.
Read this first. Then read `CLAUDE.md` (the project's rules, which are binding) and
`docs/DESIGN.md` (the full design and story).

## The game

A **cozy survival game** in 3D, low-poly, retro sci-fi. Mostly relaxing, with gentle
survival pressure.

**Premise.** It's 4023. **Gana**, a pilot from Asura, is stranded on the **Kestrel B26**,
a mining ship owned by **Ushida Industries**. Pirates attacked near Aphelion, and his
crewmate **Hale** escaped alone in the pod. After 43 days adrift, the ship is pulled
down by an unknown signal from an uncharted forest moon. The moon has the **Great
Ring** and other structures, which don't have a purpose in the game yet. **Meki**, the ship's
drone, is also the voice of the ship's computer.

**Core loop.** Explore, salvage and forage, build and grow, then improve the ship and
homestead. The ship is the parts catalogue: each build pulls a named part from the
Kestrel at a cost. For example, the galley heating coil becomes a greenhouse heater,
and there are no hot meals until it's replaced. The player chooses between stripping
the ship to survive and keeping it intact to escape.

**Tone.** Familiar at a glance (old-growth forest, mountains), strange up close (two
moons, bioluminescence, odd creatures).

## What's built (December 2026)

**Title menu** (`menu.tscn`)
- The pilot sits on top of the Great Ring at dusk.
- New Game, Load Game, and the rest of the menu.

**Act one** (`intro.tscn`, then `main.tscn`, then `crash_site.tscn`)
- An exterior flyby of the drifting ship.
- In the ship: wake-up, the cabin window, and the beacon screen in the quarters.
- The cockpit dialogue.
- The pilot seat with a hand-worked throttle lever.
- The power-routing puzzle in engineering.
- Then the landing. `ship/descent.gd` has `FLY_LANDING = true`.
- At the crash site: waking in the wreck, the damaged ship interior, and Hale's letter.

**The crash site** (`crash_site.tscn`)
- Wreck interior and exterior, a meadow, and a redwood forest.
- A creek, a waterfall and sea cliffs, and "the Gusts" (foggy hills).
- A greenhouse ruin, a farm droid, a hover bike, and junk piles.
- A day-night cycle: 24 minutes per day, two moons, stars, fireflies.

**Systems**
- Third-person player with interactables: seats, doors, terminals, a book reader,
  cooking in the galley, and Meki's first-person repair on the workbench.
- HUD: compass, minimap, vitals, objective, and a wrist terminal.
- Save and load. There's an autosave, plus named saves on a vertical slot screen
  (`ui/save_menu/`), with `SavePlaces` naming each save's location.
- Controller support (`ui/gamepad.gd`). It was tested with simulated input but hasn't
  been confirmed on a real Switch Pro controller yet.
- Audio (`audio/audio_manager.gd`). See "Audio" below.

**Not built yet.** Inventory and salvage, farming, hunger, thirst and cold, animals,
and most of the building. **Don't build story content past the landing until it has
been designed** (that's a rule in `CLAUDE.md`).

## Tech

**Engine.** Godot **4.7**, GDScript, **GL Compatibility** renderer, Jolt physics. The
binary is `~/.local/bin/godot`.

**Scenes are generated.** `tools/build_scenes.gd` builds `main.tscn`,
`crash_site.tscn` and others.
- Never hand-edit the generated `.tscn` files.
- Change the builder instead, then run `tools/safe_build.sh`: a dry run first, then
  `--apply`. It builds in a temporary worktree, validates the output and reports every
  changed file. It refuses to run with uncommitted changes, so commit first.

**Procedural assets.** Use `ship/proc_mesh.gd` (`ProcMesh`). The worked example is
`ship/mechanical_assembly.gd`: an `@tool` scene that builds its children at runtime and
sets no `owner` on them.

**Autoloads**
- `AudioManager`, `GameState` (reach it with `Game.state()`), `PauseMenu`,
  `Screenshot`, `AmbientMusic`, `PerfOverlay`, `ShaderWarmup`, `RenderScale`,
  `CameraFinish`.
- Test scripts and the scene builder run **without autoloads**. Reach autoloads through
  static helpers that create them if they're missing: `Game.state()` and
  `AudioHub.get_manager()`.

**Checks**
- `tools/check.sh --quick` compiles every script headless. Run it before every commit.
- The full `tools/check.sh` (playtests, renderer stats) and any render or shot tool
  **open Godot windows**. Only run them when the user says so.
- In headless mode, some playtests can't take screenshots. `crash_playtest` has 6
  walking failures that existed before the audio change.

**Performance.** Measured on the user's M4 MacBook Air.
- GL Compatibility on macOS goes through Apple's deprecated OpenGL, so draw calls and
  shadows are expensive.
- Current frame times: ship 17–27 ms, crash site 26–48 ms. The target is 16.7 ms
  (60 fps).
- Already done: two sun shadow cascades; flowers drawn in tiles out to 30 m; small lamps
  fade out past 20 m; big meshes keep their LODs; the Gusts fog does less work when
  far away; no MSAA.
- Biggest remaining cost: sun shadows, about 12 ms outdoors.
- `world/static_batch.gd` joins small static meshes into big ones.
  `world/render_budget.gd` culls by fog distance.

**Audio.** Follows `.claude/rules/godot-audio.md`.
- Buses: Master, with Music, SFX, Ambience, UI and Dialogue under it.
- `AudioManager` routes every player to a bus, and drives music states with an A/B
  crossfade: SILENCE, MENU, OPENING, EXPLORE, SAFE_HUB, TENSION.
- It ducks the music while the game is paused or the HUD is busy, and near the galley
  radio and the holo player.
- `audio/MUSIC_MANIFEST.md` lists every track. The menu theme, the opening piano and
  the SAFE_HUB and TENSION tracks don't exist yet.

## Working with the user

- **The user.** Ryan is a designer and music producer on a Mac, not a programmer.
  Explain in plain words.
- **Push after coding without asking.** Commit, run `tools/check.sh --quick`, and push
  to `main`. Ask first only if a push could cause a critical error. The user pulls with
  GitHub Desktop: they close Godot and discard `.uid`/`.import` noise first.
- **Don't pop up Godot windows** while the user works. Run headless checks in the
  background. Windowed renders, shots and timing runs need the user's go-ahead. Never
  try to hide or move Godot windows.
- **Never delete the user's files.** Move or keep them instead.
- **Treat visual changes carefully.** A successful compile doesn't prove a visual change
  is right. Offer before-and-after screenshots from the same camera positions.
- **Back up the save.** Before running the game, copy
  `~/Library/Application Support/Godot/app_userdata/Kestrel’s Hope/savegame.json`
  aside, and restore it afterwards.
- **Reading code.** Godot front faces wind clockwise. Seen from the front, +X is on
  screen-left. Give explicit types where GDScript can't infer them.
