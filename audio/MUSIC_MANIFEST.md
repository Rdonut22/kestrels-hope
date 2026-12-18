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
| misty | `audio/music/misty.ogg` | 3:26 | holo media player, "SAD JAZZ" | no | unknown |
| sun | `audio/music/sun.ogg` | 5:22 | holo media player, "VAPORWAVE" | no | unknown |

## Weather (`Ambience` bus)

| ID | File | Length | Where | Loop | Licensing |
|---|---|---|---|---|---|
| storm_rain | `audio/storm/storm_rain.ogg` | 2:03 | the storm after the crash (world/storm/storm.gd), outside | yes (crossfaded seam) | the user's recording, "ThunderstormRain_BW.59774.wav" (metadata: SFXB, 2014); confirm its licence before release |
| storm_rain_inside | `audio/storm/storm_rain_inside.ogg` | 2:03 | the same storm, muffled, heard inside the ship | yes | same (made from it: low-pass, a little bass) |

The lightning is timed to the thunder in this recording (`Storm.THUNDER`, seconds
into the loop). Replacing the file means finding its thunderclaps again.

## Not played

| File | Length | Note |
|---|---|---|
| `audio/music/acoustic_chill.ogg` | 62:00 | a long mix, not used by the game (a source?); unknown licensing |

## Open items

- **The original mp3s are still here.** `misty`, `sun` and `acoustic_chill` were converted
  to `.ogg` (oggenc; `misty` and `sun` at about 192 kbps like their sources,
  `acoustic_chill` at about 64 kbps like its source). The game uses only the `.ogg`
  files. The `.mp3` originals are kept and nothing uses them.
- **Missing tracks.** The menu theme, opening piano, `SAFE_HUB` and `TENSION` have no
  tracks yet. Put a file at the path in `AudioHub.TRACKS` and its state plays it.
- **Unknown details.** BPM and licensing for the unknown tracks.
