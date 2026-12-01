extends RefCounted

## The coast north of the east forest: where the land ends in sea cliffs.
## One wavy line, edge_z(x), shared by world/east_terrain.gd (the ground
## falls away beyond it), tools/build_scenes.gd (no trees or grass beyond
## it; the barrier along it) and world/cliffs/cliffs.gd (the rock walls and
## the ocean).
##
## Coordinates: the crash site's (x east, z south; heights above its flat
## ground). The sea is to the north (towards -z). The creek (world/creek/
## creek_path.gd) reaches the edge at its north end, about x = 240.

## The line's ends (it carries on straight beyond them).
const X0 := -260.0
const X1 := 1060.0
## How far down the sea is, below the crash site's flat ground.
const SEA := -85.0
## The ground drops over this many metres past the edge.
const DROP := 10.0

static var _wobble: FastNoiseLite


## The edge's z at x: around z = -234, wandering in and out by up to ~14 m.
static func edge_z(x: float) -> float:
	if _wobble == null:
		_wobble = FastNoiseLite.new()
		_wobble.seed = 418
		_wobble.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_wobble.frequency = 0.008
		_wobble.fractal_octaves = 2
	x = clampf(x, X0, X1)
	return -234.0 + _wobble.get_noise_1d(x) * 14.0


## How far past the edge (x, z) is, towards the sea (negative: inland).
static func past(x: float, z: float) -> float:
	return edge_z(x) - z


## The ground at (x, z) falling away past the edge: `h` is the ground there
## without the cliff.
static func cut(x: float, z: float, h: float) -> float:
	var p := past(x, z)
	if p <= 0.0:
		return h
	return lerpf(h, SEA - 6.0, smoothstep(0.0, DROP, p))
