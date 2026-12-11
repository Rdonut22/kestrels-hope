# Junk piles

`junk_pile.gd` (`JunkPile`) builds a heap about `height` metres tall
(1.8 = six feet): a buried core of torn-up earth (a rough mound,
`core` x the height, in the crash site's dirt material), with parts
dropped all over it, biggest first, each turned and tipped at random and
coming to rest on what's already there (a height grid). A part caught up
higher than the heap's outline (the core's shape, raised a little) rolls
off outward, as it would topple. Parts lie loose round the foot too. Same
seed, same heap. Group `salvage_pile`. Placed in the crash site by
`tools/build_scenes.gd`: JunkPile (past the breach, 1.8 m), JunkPileNose
(1.6 m) and JunkPileWing (1.4 m).

Exported: `seed`, `height`, `core`, `count`, `spread`, `part_scale`,
`strays`, `settle`, `preview_in_editor`.

## The parts (junk_parts.glb)

From the user's `Meshy_AI_Greebles_5_20261128_texture.glb`: one 2.75-million
triangle mesh of 39 parts laid out on a sheet (125 MB, 4k textures).
`tools/junk/make_junk_parts.py` cuts it into its parts (by their outlines
seen from above), simplifies each one to 220-1400 triangles with its UVs
kept (pymeshlab), and writes `junk_parts.glb`: 39 meshes `part_01`...`part_39`,
about 36k triangles in all, lying as modelled (flat side down, +Y up),
centred, bottoms at y = 0, scaled 4.5 (parts about 0.4 to 1.4 m). Textures
shrunk to 2048 (colour, normal) and 1024 (metal/roughness), JPEG:

    python3 tools/junk/make_junk_parts.py Meshy_AI_Greebles_5_20261128_texture.glb world/junk/junk_parts.glb

The extracted textures (`junk_parts_0/1/2.jpg`) import VRAM-compressed
with 3D detection off, so Godot on another machine doesn't rewrite their
`.import` files.

`junk_metal.gdshader` weathers them: duller, rust and grime in patches,
dirt splashed up from the ground, dust on the tops.

`tools/junk_pile_preview.gd` renders one pile on plain ground;
`tools/junk_shots.gd` renders the piles in the crash site.
