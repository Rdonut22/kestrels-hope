# Kestrel's Hope — Game Design

A cozy survival game. A lone pilot crash-lands his ship, the **Kestrel B26**,
on an uncharted forest world. The wreck becomes home. You salvage the ship's
own parts to build hacked-together tech, farm, forage and slowly turn a crash
site into a homestead — or rebuild the Kestrel and leave.

Tone: **mostly relaxing, with gentle survival pressure.** Familiar at a
glance (old-growth pine forest, granite mountains), strange up close.

---

## What exists today

- **Space version** (`main.tscn`): full ship interior — glass canopy cockpit,
  kitchen, lounge with curved viewport, quarters with sleeping pods, bathroom,
  engineering, gunner seat, padded arch, wall exhaust. Coffee machine, personal
  log, ship computer, sleeping. B26 exterior shell.
- **Crash site** (`crash_site.tscn`): damaged interior (breach, debris, sparks,
  emergency lights), pixel-art old-growth forest, meadow, pond, butterflies,
  separate mountain peaks, two daytime moons, crash trail, smoke.
- **Character**: low-poly pilot with robotic right arm (glowing palm),
  procedural walk animation. Placeholder until a proper model (.glb with
  skeleton + walk/idle animations) is made.
- **Day–night cycle** (crash site): 24-minute day, moving sun, dusk/dawn
  colours, stars and moonlight, fireflies at night, sleep to morning, clock
  on the ship computer. Press **T** to skip ahead an hour.
- **Tools**: `tools/build_scenes.gd` regenerates the scenes;
  `tools/playtest.gd` and `tools/crash_playtest.gd` test them.

---

## Core loop

**Explore → salvage & forage → build & grow → improve ship & homestead**,
with the freedom to just sit in the lounge with coffee and a book.

---

## Salvage-based building

The ship is the parts catalogue. Builds use **specific, named components**
pulled from the Kestrel, and every part pulled has a cost.

| Build | Parts | Trade-off |
|---|---|---|
| Moisture harvester | Frion accelerator (climate control) + mesh | Ship climate control goes offline |
| Solar irrigation | Hull solar collectors + coolant pump + fuel line tubing | Less power for ship systems |
| Hydroponics rack | Cockpit display panels (grow lights) + reactor bypass coupling | Fewer cockpit displays |
| Greenhouse | Cockpit / lounge window glass + frame | — |
| Greenhouse heater | Galley heating coil | No hot meals until replaced |
| Plant scanner (arm upgrade) | Nav array scrap | — |
| Medicine still | Reactor shielding | Reactor runs less safely |

**Strip it to survive, or keep it intact to escape?** Players can build a full
homestead, a working ship, or something in between.

**Difficulty range**
- *Easy*: one or two parts, no tools — rain barrel, compost bin, planters.
- *Medium*: several parts + workbench — moisture harvester, solar irrigation.
- *Hard*: rare forest parts, a repair minigame (rerouting wires, balancing
  power), or a prerequisite tool — hydroponics bay, long-range comms, reactor fix.

Visual style: improvised — mismatched panels, exposed wires, tape, crates as
planters.

---

## Relax activities (no goal required)

- Farming: plant, water, harvest; ship-ration seeds and alien crops
- Reading in the lounge: books with lore, the pilot's past, planet guides
- Small repairs: flickering lights, panels, tuning the coffee machine
- Foraging: mushrooms, berries, herbs — vary by area and time of day
- Making medicine at the workbench from foraged plants
- Cooking in the galley
- Scanning plants and creatures with the robot arm → journal
- Sitting (pilot seat, couch, pond edge) with the camera pulling back
- Fishing in the pond, campfire under the two moons, decorating the ship
- Morning routine: wake in the pod, coffee, check the log, look outside
- Coffee goal: find/grow an alien coffee-like bean

---

## Survival (cozy, but present)

- **Hunger**: ~one good meal a day. Soft penalties first (slower, no sprint,
  slower building), dangerous only after days of neglect.
- **Thirst**: tied to moisture harvester, rain catchers, pond filter.
- **Cold at night**: inside is warmer (more so once the breach is patched or a
  heater is built); outside needs a campfire, warm clothes or hacked heat.
- **Health & medicine**: injuries from falls, animals, cold, bad food. Heal with
  medicine you make — no instant health packs.
- **Wild animals**: mostly harmless and skittish; some territorial (warn first);
  a few nocturnal predators. Deal with them by avoiding, scaring off, taming or
  fighting. Lights, fences and a perimeter alarm protect the homestead.
- **Rule**: danger scales with what you're doing. Home in daylight is safe;
  the forest at dusk is risky but pays better.

**Difficulty modes**: *Cozy* (needs barely matter, animals never attack),
*Normal* (default, gentle needs), *Stranded* (harsher needs, nights, animals).

---

## Day–night cycle

- Full day ≈ 24 real minutes (1 game hour = 1 real minute), adjustable.
- Sun moves; sky goes blue → orange/pink → dark with stars; moons rise at night.
- Fog/haze tint follows time of day. Ship emergency lights become a beacon.
- Sleeping skips to morning. Ship computer shows local time.
- Drives crop growth, moisture collection (fog at night), solar power (day only).
- Night: fireflies over the pond, butterflies gone, bioluminescent plants.

---

## Making it feel otherworldly

**Familiar at a glance, strange up close.**

- **Sky**: two moons on different cycles (occasional eclipses), a ringed gas
  giant or planetary ring, slightly teal/lavender sky, long colourful sunsets,
  auroras, a non-Earth day length.
- **Plants**: bioluminescence at night; plants that react (curling ferns,
  flowers that follow you, spore pods); pockets of purple trees, red grass,
  crystal flowers; spiral bark, glowing hanging seed pods.
- **Creatures**: six-legged grazers, floating jellyfish drifters, four-winged
  birds, glowing or swarming butterflies; big things heard at night but rarely
  seen.
- **Landscape**: a few floating boulders, crystal outcrops, perfectly round
  stones, giant half-buried spiral shells; something hidden in the mountains
  (a spire, ruins).
- **Atmosphere**: glowing pollen in light shafts, coloured dawn fog, slightly
  floaty jumps (0.94 g), faintly glowing rain, odd lightning.
- **Sound**: birdsong that's melodic but wrong, the forest humming, sudden
  silence before something big passes.
- **Mystery**: signs of earlier visitors, another wreck, the robot arm reacting
  to certain places, rhythmic signals on the radio, animals that seem to watch.

---

## Story beats

- **Distress beacon** occasionally picks up static, voice fragments, coordinates.
- **Ship's log** becomes a journal of being stranded.
- **The photo in the locker** slowly reveals who he left behind.
- Over time the wreck becomes a home: patched hull, garden outside the breach,
  string lights, campfire.

---

## HUD plan

- Always on, minimal: compass strip at top (ship + waypoints, sun/moon time
  icon), small pixel mini-map in a corner (projected-hologram look),
  survival icons that appear only when low, interaction prompts.
- **Wrist computer** in the robot arm (Tab): he raises his arm, camera moves
  in, full-screen hologram in the palm's blue. Tabs: Map (fog of war, pins),
  Inventory, Builds, Journal, Ship status, Vitals. Could start glitchy after
  the crash and unlock features as it's repaired.
- Option: "clean screen" setting hiding compass and mini-map.

---

## Known chores

- Godot adds `uid=` to `ui/terminal_theme.tres` and
  `world/materials/smoke.tres` on first open (shows as changes in GitHub
  Desktop — safe to discard). Fix the builder to save them with a uid.

---

## Story so far

November, 4023. The **Kestrel B26** is a mining vessel owned by **Ushida
Industries**. After a failed mission near **Aphelion**, pirates struck on the
outer rim. **Gana**, a pilot from **Asura**, and **Hale** were the only crew. Hale
escaped alone in the pod (see "Act one opening"). The Kestrel has drifted for 43 days with navigation dead
and fuel running low, until it reaches an uncharted green world. In orbit,
the ship picks up an **unidentified signal** from the surface; scanning it
overloads the nav array and the Kestrel is pulled down. The signal comes from
the surface; its source is still to be designed. The Great Ring is one of
many structures on the moon that don't have a purpose in the game yet.


---

## Vehicle idea (decide next session)

A way to get around the forest faster. Options:
- **Speeder bike**: salvaged from the cargo hold or built from ship parts
  (thruster, repulsor coils, seat). Fast, loud, carries salvage; good for
  long trips. Could be a mid-game build that needs repairing first.
- **Hoverboard**: smaller, nimble, fun for weaving between giant trunks and
  doing jumps; less carrying capacity. Could be an early hacked build.
- Fits the salvage theme either way: pulling the parts costs something on
  the ship. Needs fuel/charge (solar?). Night riding with a headlight.

---

## Sound plan

- Generate in code: ship hum, computer beeps, sparks, alarms, coffee machine.
- Free libraries (Freesound, Kenney, OpenGameArt): birds, wind, creek,
  footsteps on metal and grass.

---

## Suggested build order

1. ~~Day–night cycle~~ (done)
2. Start menu + opening crash sequence (space → crash site) — see "Act one opening"
2b. HUD: compass + mini-map, then wrist computer
3. Inventory, pickups and salvage (pull named parts from the ship)
4. Moisture harvester + first garden plot
5. Hunger / thirst / cold with difficulty modes
6. Night bioluminescence, alien plants, floating rocks, ambient sound
7. Solar power and irrigation; workbench; medicine; cooking
8. Animals; reading in the lounge; sitting; repairs; greenhouse; hydroponics

## Act one opening (revised December 2026)

This replaces the space part of the October act one plan below wherever they
disagree. Nothing else happens in space: no other scenes or dialogue, and
the ore is cut from the story.

### Space

1. **Flyby.** The Kestrel floating in space, then the camera pans through
   each room.
2. **Wake up.** Gana asleep in the quarters. Meki (who is also the ship's
   computer) floats over and wakes him.
   - Gana: "Another day drifting nowhere... maybe the corporation got my
     signal."
   - Meki: "Morning, Gana. Ship diagnostics: turbine is badly damaged, fuel
     remains low at 12%."
   - Gana: "Wh... where are we?"
   - Meki: "We've been drifting off course for 43 days. I received a signal
     from this moon and was forced to stabilize the Kestrel in her orbit."
   - Gana: "...Moon?"
   - Meki: "See for yourself."
3. **The window.** Gana interacts with the window; it fills the screen. A
   distant swell of piano and pads. The forest moon turns below as the
   Kestrel orbits, half in shadow, half lit, with a glowing horizon line.
4. **Clues in the quarters.** A photo of Angel on the desk. The wall
   computer: EMERGENCY BEACON, 43 days ago. "Mayday, this is the Kestrel.
   We've been attacked by pirates off our mining course near Aphelion.
   Requesting extraction." ... NO REPLY.
   - It is a screen on the desk terminal, always showing the beacon still
     transmitting and no reply received. Using it leans the view in to read
     it; no dialogue box.
   - Leaving the quarters before checking the beacon stops Gana: "I should
     check the beacon." (once per attempt)
5. **Explore** a few things.
6. **Cockpit.** Entering, Gana stops in place while the dialogue plays.
   - Meki: "Gana, we have very low fuel and the left turbine is badly
     damaged. We'll have to attempt a landing on this moon."
   - Gana: "What are the odds of survival?"
   - Meki: "23 percent."
   - Gana: "And they say droids don't have empathy."
7. **The lever.** Gana sits in the pilot seat and can look at the dashboard
   and the center console. The left lever (the throttle) highlights when
   looked at. It is worked by hand: hold W to take hold of it and push the
   mouse forward to drive it up its curved slot, stiffer the further it goes.
   Without power it fights back, and part way up the engine struggles and the
   lever snaps back down.
   - Meki: "I'll have to reroute the power. Meet me in engineering."
8. **Power routing puzzle.** Gana hooks Meki up to the circle panel in
   engineering and solves the routing puzzle: a real switchboard of cable
   sections on toothed gears, turned with a key. It starts with everything
   still wired to the burnt-out main cell A; the way out is to route backup
   cell B round it (`interactables/routing/`, `ui/reroute_puzzle.gd`).
9. **Back in the cockpit.** Turn everything on (Meki: "Everything's live.
   Ease the throttle up, Gana.") and use the remaining fuel to land. The
   throttle now stays where it's left and the engine spools up with it;
   pushed to the top stop, cinema mode.
10. **The fall.** A far zoomed-out view of the forest: a tiny speck of a
    ship going down from the sky.

### The crash site (its own scene)

11. **Waking.** Gana comes to from a concussion in the pilot seat, at dusk.
    The planet feels unforgiving at first. The ship is dark: red backup
    lighting throughout, exposed electrical wiring, leaking fluids.
12. **Meki** is damaged in the crash. His repair happens here, on the
    workbench, after the crash, not in space. Built (December 2026,
    `interactables/meki_repair/`), seen through Gana's own eyes:
    - *Scan.* E at the bench; the overhead scanner passes a sheet of light
      over him. "Power circuit interrupted. Blown fuse detected."
    - *Turn him.* Drag to roll him on the bench; he locks onto each portion.
      The hatch is the hub on his side.
    - *Open him.* Four nuts, one at a time, with the ratchet; then the panel.
    - *The fuse.* Out with the burnt one, in with a new one, and the
      welding torch secures both ends.
    - *Close him.* Panel, then the four nuts. Only the last one starts him:
      silence, a hum, status lights, machinery, his lens, awake.
    - Leaving part way keeps every step, and it's all in the save.
    - No inventory wheel, checklist, progress bars or "completed" banner:
      having the tool or part is enough. The control module isn't used.
13. **Hale's letter.** In the lounge the bookcase has been knocked over, and
    the letter is on the floor:

    > Gana,
    > I held them off from engineering as long as I could. I couldn't get to
    > you. I'm taking the escape pod.
    > It doesn't make sense. The pirates knew our course. Ushida might have
    > had a part in this. There's something they didn't want us to know.
    > Send my wife my love.
    > Hale

### Backstory changes

- During the attack Gana and Hale locked themselves in different rooms:
  Gana in the quarters, Hale in engineering. Hale couldn't reach Gana, so he
  left alone in the escape pod.
- Ushida set them up. The letter only raises the suspicion; the full truth
  comes out later on the planet.
- Cut: the ore, the full hold, the corrupted HALE file, Hale's letter
  interrupting the landing, the free time before landing, the HUD tabs
  gating the landing.

### Open questions

- Why the pirates left without breaking into the quarters.

### Built code to remove or rework

Removed from the design; the code still exists until it is reworked:
the seat menu (Panel / Kestrel drive / Stand), the windshield HUD tabs and
landing gate, the corrupted HALE file and the letter in Meki's box, the
80-second steered descent (`ship/descent.gd`, replaced by a short lever push
and the wide cinematic), waking in the quarters (`world/wake_up.gd`, now the
pilot seat), and the Meki repair in space (now at the crash site, step 12; the old
repair screen, `ui/repair_bench.gd`, is no longer used by anything).
