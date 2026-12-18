# Music manifest

Every music track in the game: where it plays, how, and what's known about it.
How the music works is in `audio/audio_manager.gd`, and the rules it follows are in
`.claude/rules/godot-audio.md`.

**Buses.** The score goes to `Music`, which is ducked under menus and screens and
faded near in-world music. In-world music (the radio and the holo player) goes to
`Ambience`.

**Licensing.** "The user's" means Ryan made it. "Unknown" means it still needs
checking before streaming or release.

## Score (non-diegetic, `Music` bus)

| ID | File | Length | State / where | Loop | BPM | Stems | Licensing |
|---|---|---|---|---|---|---|---|
| menu_theme | `audio/menu_theme.ogg` | — | `MENU` | yes | — | 1 | **TODO: no file yet** (the menu is silent) |
| opening_piano | `audio/music/opening_piano.ogg` | — | `OPENING` (intro, into the ship) | yes | — | 1 | **TODO: no file yet** |
| opening_melody | `audio/music/opening_melody.ogg` | 0:26 | crossfades in at the cabin window (opening_cinematic.gd), once | no | unknown | 1 | unknown |
| crash_site | `audio/music/crash_site.ogg` | 2:50 | `EXPLORE`: AmbientMusic cues inside the crash site's perimeter | no (cues start at random points) | unknown | 1 | the user's (6:40–9:30 of their track) |
| wilds | `audio/music/wilds.ogg` | 3:25 | `EXPLORE`: cues beyond the perimeter | no (cues) | unknown | 1 | the user's (18:15–21:40 of their track) |
| greenhouse | `audio/music/greenhouse.ogg` | 4:00 | `EXPLORE`: plays the whole time Gana is inside the greenhouse | yes | unknown | 1 | the user's (29:50–33:50 of another of their tracks) |
| — | — | — | `SAFE_HUB`, `TENSION` | — | — | — | **TODO: no tracks yet** (silent) |

`SILENCE` plays nothing, so the ambience carries the scene. That's the state after
the opening's window scene, in the ship, and while loading from the title.

**Anti-fatigue.** `EXPLORE` is mostly silent. A cue of about a minute fades in and out
now and then, and once in a while a fuller, shorter swell (ambient_music.gd). Only the
greenhouse loops, and only while Gana is inside it.

## In-world music (diegetic, `Ambience` bus)

| ID | File | Length | Where | Loop | Licensing |
|---|---|---|---|---|---|
| radio_song | `audio/galley/radio_song.ogg` | 3:51 | the galley radio (GalleyRadio), through its radio chain | yes | the user's |
| misty | `audio/music/misty.mp3` | 3:26 | holo media player, "SAD JAZZ" | no | unknown |
| sun | `audio/music/sun.mp3` | 5:22 | holo media player, "VAPORWAVE" | no | unknown |

## Not played

| File | Length | Note |
|---|---|---|
| `audio/music/acoustic_chill.mp3` | 62:00 | a long mix, not used by the game (a source?); unknown licensing |

## Open items

- **mp3 to ogg.** `misty`, `sun` and `acoustic_chill` are still `.mp3`. Converting them
  needs an encoder (ffmpeg), which this Mac doesn't have.
- **Missing tracks.** The menu theme, opening piano, `SAFE_HUB` and `TENSION` have no
  tracks yet. Put a file at the path in `AudioHub.TRACKS` and its state plays it.
- **Unknown details.** BPM and licensing for the unknown tracks.
