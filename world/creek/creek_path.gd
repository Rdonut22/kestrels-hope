extends RefCounted

## The creek east of the crash site: one winding line from the south end of
## the east forest north towards the coast (where the cliffs will be), and
## its water, falling steadily downstream. Shared by world/east_terrain.gd
## (which cuts its channel into the ground), tools/build_scenes.gd (which
## keeps trees and grass out of it) and world/creek/creek.gd (which lays the
## creek bed and the water in it). It ends at the cliff edge, where it goes
## over as a waterfall (world/cliffs/waterfall.gd).
##
## Coordinates: the crash site's (x east, z south; heights above its flat
## ground, as in east_terrain.gd). POINTS run upstream (south) to downstream
## (north).

const POINTS := [
	Vector2(212.0, 170.0), Vector2(226.0, 130.0), Vector2(238.0, 95.0), Vector2(232.0, 60.0),
	Vector2(219.0, 28.0), Vector2(214.0, -5.0), Vector2(226.0, -40.0), Vector2(242.0, -75.0),
	Vector2(240.0, -110.0), Vector2(228.0, -145.0), Vector2(232.0, -180.0), Vector2(240.0, -225.0), Vector2(240.0, -232.0),
]
## The water's surface at the upstream and downstream ends (at the lip of
## the waterfall the water itself dips a little lower as it speeds up over
## the brink: BRINK over the last BRINK_RUN metres, world/creek/creek.gd).
const WATER_TOP := 0.8
const WATER_END := 0.15
const BRINK := 0.3
const BRINK_RUN := 6.0
## How far below the water the bed is.
const DEPTH := 0.5
## How far the water (world/creek/creek.gd) stands above water(s), so it
## fills the whole bed and its stones sit just under the surface.
const RAISE := 0.15
## The channel: a flat bed out to BED_HALF from the centre line, its banks
## easing up to the ground by BANK_OUT.
const BED_HALF := 2.5
const BANK_OUT := 7.5
## The creek's own finer ground (world/creek/creek.gd) reaches STRIP_HALF
## from the line; under it the terrain's coarse 4 m mesh is dropped by up to
## TERRAIN_DROP (tapering to nothing at the strip's edge) so it can't poke
## through.
const STRIP_HALF := 10.0
const TERRAIN_DROP := 1.1

static var _cum: PackedFloat32Array


static func length() -> float:
	_measure()
	return _cum[_cum.size() - 1]


## The closest point on the creek's line to (x, z): [distance, distance
## along the creek from its upstream end, the line's direction there].
static func nearest(x: float, z: float) -> Array:
	_measure()
	var p := Vector2(x, z)
	var best := INF
	var best_s := 0.0
	var best_dir := Vector2.UP
	for i in POINTS.size() - 1:
		var a: Vector2 = POINTS[i]
		var b: Vector2 = POINTS[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			best_s = _cum[i] + ab.length() * t
			best_dir = ab.normalized()
	return [best, best_s, best_dir]


## Where the creek is `s` metres from its upstream end: [position, direction].
static func at(s: float) -> Array:
	_measure()
	s = clampf(s, 0.0, length())
	for i in POINTS.size() - 1:
		if s <= _cum[i + 1] or i == POINTS.size() - 2:
			var a: Vector2 = POINTS[i]
			var b: Vector2 = POINTS[i + 1]
			var t := (s - _cum[i]) / maxf(_cum[i + 1] - _cum[i], 0.001)
			return [a.lerp(b, t), (b - a).normalized()]
	return [POINTS[0], Vector2.UP]


## The water's height `s` metres downstream.
static func water(s: float) -> float:
	return lerpf(WATER_TOP, WATER_END, clampf(s / length(), 0.0, 1.0))


## The water's surface as drawn, `s` metres downstream: water() plus RAISE,
## dipping over the brink of the waterfall.
static func surface(s: float) -> float:
	var k := smoothstep(length() - BRINK_RUN, length(), s)
	return water(s) + RAISE - BRINK * k * k


## How far `p` (a point in the crash site's coordinates: feet, say) is under
## the creek's surface; 0 out of the water.
static func wade_depth(p: Vector3) -> float:
	if not near(p.x, p.z):
		return 0.0
	var n := nearest(p.x, p.z)
	return maxf(0.0, water(n[1]) + RAISE - p.y)


## The ground at (x, z) with the channel cut into it: `h` is the ground
## there without the creek.
static func carve(x: float, z: float, h: float) -> float:
	if x < 180.0 or x > 275.0 or z < -240.0 or z > 185.0:
		return h
	var n := nearest(x, z)
	var d: float = n[0]
	if d >= BANK_OUT:
		return h
	var bed := water(n[1]) - DEPTH
	var k := smoothstep(BED_HALF, BANK_OUT, d)
	return minf(h, lerpf(bed, h, k))


## How far the coarse terrain mesh sits below the true ground at (x, z),
## under the creek's own ground strip.
static func terrain_drop(x: float, z: float) -> float:
	if x < 180.0 or x > 275.0 or z < -240.0 or z > 185.0:
		return 0.0
	var d: float = nearest(x, z)[0]
	return TERRAIN_DROP * (1.0 - smoothstep(BANK_OUT - 1.0, STRIP_HALF, d))


## True if (x, z) is within `margin` of the creek's banks (no trees there).
static func near(x: float, z: float, margin := 0.0) -> bool:
	if x < 170.0 - margin or x > 285.0 + margin or z < -250.0 - margin or z > 195.0 + margin:
		return false
	return float(nearest(x, z)[0]) < BANK_OUT + margin


static func _measure() -> void:
	if not _cum.is_empty():
		return
	_cum = PackedFloat32Array([0.0])
	for i in POINTS.size() - 1:
		_cum.append(_cum[i] + (POINTS[i + 1] as Vector2).distance_to(POINTS[i]))
