extends RefCounted

## The west coast, beyond the east forest (east_terrain.gd's +x stretch):
## where the land ends in sea cliffs, and the sun sets over the sea.
## One wavy line, edge_z(x), shared by world/east_terrain.gd (the ground
## falls away beyond it), tools/build_scenes.gd (no trees or grass beyond
## it; the barrier along it) and world/cliffs/cliffs.gd (the rock walls and
## the ocean).
##
## Coordinates: the crash site's (heights above its flat ground). On the
## compass (ui/nav_compass) +x is north and -z west: the sea is to the west
## (towards -z). The creek (world/creek/creek_path.gd) reaches the edge at
## its -z end, about x = 240.

## The line's ends (it carries on straight beyond them).
const X0 := -260.0
const X1 := 1060.0
## How far down the sea is, below the crash site's flat ground.
const SEA := -85.0
## The ground drops over this many metres past the edge.
const DROP := 2.5

static var _wobble: FastNoiseLite
static var _coves: FastNoiseLite


## The edge's z at x: around z = -234, in broad bays and headlands (up to
## ~45 m either way) with smaller coves between, so from the edge you look
## across at the cliff faces. Where the creek reaches the coast (x about
## 240) the land juts out a little, so its mouth is on a headland.
static func edge_z(x: float) -> float:
	if _wobble == null:
		_wobble = FastNoiseLite.new()
		_wobble.seed = 418
		_wobble.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_wobble.frequency = 0.007
		_wobble.fractal_octaves = 2
		_coves = FastNoiseLite.new()
		_coves.seed = 902
		_coves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_coves.frequency = 0.03
	x = clampf(x, X0, X1)
	var z := -234.0 + _wobble.get_noise_1d(x) * 45.0 + _coves.get_noise_1d(x) * 14.0
	# The creek's mouth: keep the land up to the creek's end (z = -225).
	var creek := 1.0 - smoothstep(10.0, 40.0, absf(x - 240.0))
	return minf(z, lerpf(z, -232.0, creek))


## How far past the edge (x, z) is, towards the sea (negative: inland).
## Measured square to the coast (roughly): on a slanting stretch the z gap
## is shortened by the slant, so the drop lines up with the rocks there.
static func past(x: float, z: float) -> float:
	var slope := (edge_z(x + 2.0) - edge_z(x - 2.0)) / 4.0
	return (edge_z(x) - z) / sqrt(1.0 + slope * slope)


## The coast's slant at x (dz/dx).
static func slope(x: float) -> float:
	return (edge_z(x + 2.0) - edge_z(x - 2.0)) / 4.0


## The coast's own fine ground (world/cliffs/cliffs.gd) runs from STRIP_IN
## inland of the edge to STRIP_OUT past it, on a 1 m grid: on its own, the
## terrain's coarse 4 m mesh starts sloping down a few metres before the
## edge. The coarse mesh sits just under it (TERRAIN_DROP, so the two don't
## flicker), and the strip's inland edge tucks under the coarse mesh, so
## you step up onto the strip and can't end up beneath it.
const STRIP_IN := 7.0
const STRIP_OUT := 4.0
const TERRAIN_DROP := 0.15
const STRIP_TUCK := 0.4


## How far the coarse terrain mesh sits below the true ground at (x, z).
static func terrain_drop(x: float, z: float) -> float:
	if x < 94.0:
		return 0.0
	return TERRAIN_DROP * smoothstep(-STRIP_IN - 2.0, -STRIP_IN + 0.5, past(x, z))


## The ground at (x, z) falling away past the edge: `h` is the ground there
## without the cliff.
static func cut(x: float, z: float, h: float) -> float:
	var p := past(x, z)
	if p <= 0.0:
		return h
	return lerpf(h, SEA - 6.0, smoothstep(0.0, DROP, p))
