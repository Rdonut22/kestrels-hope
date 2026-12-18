# Audio

Drop sound files here.

- `menu_theme.ogg` (or `.mp3` / `.wav`): start-menu music. Plays automatically
  on loop with a fade-in when the file exists.
- `wind_ambience.ogg`: wind ambience outside the crashed ship. Starts the first
  time the player steps out, loops while outside, fades down inside
  (world/outdoor_music.gd).
- `steps/grass_1-6.ogg`: single footsteps cut from "running footstep on grass"
  (evanaeva, Pixabay). Played at random with pitch variation on each foot
  touchdown on grass (player.gd + character_model.gd footstep signal).
- `intro_music.ogg`: intro cinematic music; starts as the ship flies past.
- `space_hum.ogg`: space hum, used in the intro and looped aboard the ship
  in space (ship/ship_hum.gd).
- `thruster_flyby.ogg`: jet ship pass-by for the intro flyby (peak at 4.2 s,
  synced to the pass via THRUST_PEAK in intro.gd).
- `steps/wade_1-4.ogg`, `steps/wade_loop.ogg`: splashes (one per footstep)
  and a seamless 2.6 s swish, cut from the first 3 s of the user's swimming
  recording ("Swimming_BW"); played while wading the creek (player.gd).
- `tree_creak.ogg`: a tree creaking (the user's "EX_SW ambience wood tree
  gratting"); played now and then far off in the forest at a few pitches
  (world/tree_creaks.gd).
- `type_blip.ogg`: soft blip per typed character in the intro narration (generated).

- `door_slide.ogg` — pneumatic hiss and soft thunk for the sliding doors
  (synthesised with ffmpeg).

- `music/greenhouse.ogg`: the greenhouse's music, cut from 29:50-33:50 of one of the
  user's tracks; loops while Gana is inside the greenhouse (world/ambient_music.gd).

## Lounge holo-player music (user-supplied)

- `music/misty.mp3` — "Misty" (Beegie Adair), the Sad Jazz selection.
- `music/sun.mp3` — "Sun", the Vaporwave selection.

## Sound effects (synthesised)

`sfx/` — thunk (wrong part), click (part seated), spark, weld, boot (Meki
waking), power_on (relay clunk + hum), beep (Meki). Generated with numpy
and encoded with ffmpeg.

## Inside the wreck (crash site)

- `steps/ship_1-8.wav`: single steps cut from the user's "FootstepsCement_BW"
  recording, peak-normalised. Played on the ship's deck (aboard in space, and
  inside the wreck) by player.gd.
- `wreck/emergency_buzz.wav`: 6 s seamless loop, the backup cell's emergency
  lights buzzing (synthesised mains hum + ballast whine). Plays faintly inside
  the wreck until the power is rerouted; then the ship's hum takes over
  (ship/wreck_ambience.gd).
- `wreck/hull_tick_1-2.wav`, `wreck/hull_groan_1-2.wav`: the bent hull
  ticking and groaning as it settles (synthesised); played now and then at
  random spots near Gana while he's inside (ship/wreck_ambience.gd).
- The outdoor wind (`wind_ambience.ogg`) is silent inside the wreck (faded
  out and stopped, world/outdoor_music.gd); the buzz is barely there (-50 dB)
  and the hull settles only every 14-32 s, so inside is mostly quiet apart
  from the sparking wires (every 3-10 s) and the lights' flickers.
- `wreck/light_flicker.ogg` (to add, a real recording): a failing light
  flickering, played from the emergency light nearest Gana on each flicker
  (world/crash_story.gd). Until it's there the lights flicker silently.
  Candidate: "Lights Flicker on and some electrical Noises" by mmaruska,
  CC0, https://freesound.org/s/232446 (cut the flicker out, ~1-2 s).

## Gana in the cold (to add, real recordings)

- `cold/shiver_1.ogg` .. `cold/shiver_3.ogg`: Gana shivering out loud, a
  shaky "brr" or chattering breath, 1-3 s each. Played now and then on a
  shiver burst when he's standing still in the cold (character/cold/
  cold_body.gd); any that exist are used, none means he shivers silently.
  Candidates (CC0, freesound.org): "trembling cold" by stuniverso
  (https://freesound.org/s/761567), "shiver" by Alivvie
  (https://freesound.org/s/436785), "Chattering Teeth" by danlucaz
  (https://freesound.org/s/517676).
