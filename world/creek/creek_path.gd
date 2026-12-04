extends RefCounted

## The creek east of the crash site: one winding line from the south end of
## the east forest north towards the coast (where the cliffs will be), and
## its water, falling steadily downstream. Shared by world/east_terrain.gd
## (which cuts its channel into the ground), tools/build_scenes.gd (which
## keeps trees and grass out of it) and world/creek/creek.gd (which lays the
## creek bed and the water in it). It ends at the cliff edge, where it goes
## over as a waterfall (world/cliffs/waterfall.gd).
##
## The line is a smooth curve through POINTS (upstream (south) to
## downstream (north)), wandering off it in small meanders (up to MEANDER
## metres either way; none near the ends), kept as a fine chain of points
## every STEP metres.
##
## Coordinates: the crash site's (x east, z south; heights above its flat
## ground, as in east_terrain.gd).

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
## easing up to the ground, each side by its own bank_out() (BANK_MIN to
## BANK_OUT: steep cut banks in places, long gentle ones in others).
const BED_HALF := 2.5
const BANK_MIN := 5.0
const BANK_OUT := 9.0
const MEANDER := 3.5
const STEP := 2.0
## The creek's own finer ground (world/creek/creek.gd) reaches STRIP_HALF
## from the line; under it the terrain's coarse 4 m mesh is dropped by up to
## TERRAIN_DROP (tapering to nothing at the strip's edge) so it can't poke
## through.
const STRIP_HALF := 10.0
const TERRAIN_DROP := 1.1

static var _pts: PackedVector2Array
static var _cum: PackedFloat32Array
## For nearest(): the line's segments listed by BUCKET-metre bands of z
## (each band holding those within NEAR_REACH of it).
const BUCKET := 8.0
const NEAR_REACH := 24.0
static var _bands: Array = []
static var _band_z0 := 0.0
static var _banks: FastNoiseLite


static func length() -> float:
	_measure()
	return _cum[_cum.size() - 1]


## The closest point on the creek's line to (x, z): [distance, distance
## along the creek from its upstream end, the line's direction there, side
## (+1 or -1: which bank)]. Further than NEAR_REACH from the line the
## distance is only known to be large.
static func nearest(x: float, z: float) -> Array:
	_measure()
	var p := Vector2(x, z)
	var best := 1.0e6
	var best_s := 0.0
	var best_dir := Vector2.UP
	var side := 1.0
	var band := int(floor((z - _band_z0) / BUCKET))
	if band < 0 or band >= _bands.size():
		return [best, best_s, best_dir, side]
	for i: int in _bands[band]:
		var a := _pts[i]
		var ab := _pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			best_s = _cum[i] + ab.length() * t
			best_dir = ab.normalized()
			side = 1.0 if best_dir.cross(p - a) >= 0.0 else -1.0
	return [best, best_s, best_dir, side]


## Where the creek is `s` metres from its upstream end: [position, direction].
static func at(s: float) -> Array:
	_measure()
	s = clampf(s, 0.0, length())
	var i := clampi(int(s / STEP), 0, _pts.size() - 2)
	while i > 0 and _cum[i] > s:
		i -= 1
	while i < _pts.size() - 2 and _cum[i + 1] < s:
		i += 1
	var a := _pts[i]
	var b := _pts[i + 1]
	var t := clampf((s - _cum[i]) / maxf(_cum[i + 1] - _cum[i], 0.001), 0.0, 1.0)
	return [a.lerp(b, t), (b - a).normalized()]


## How far from the line the bank on `side` reaches its top, `s` metres
## downstream: it varies along the creek, the two sides differently.
static func bank_out(s: float, side: float) -> float:
	_measure()
	var n := _banks.get_noise_1d(s + side * 157.0) * 0.5 + 0.5
	return lerpf(BANK_MIN, BANK_OUT, clampf(n * 1.3 - 0.15, 0.0, 1.0))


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
	var k := smoothstep(BED_HALF, bank_out(n[1], n[3]), d)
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
	_banks = FastNoiseLite.new()
	_banks.seed = 733
	_banks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_banks.frequency = 0.03
	var wander := FastNoiseLite.new()
	wander.seed = 2208
	wander.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wander.frequency = 0.025
	wander.fractal_octaves = 2
	# The smooth curve through POINTS (Catmull-Rom), finely.
	var fine := PackedVector2Array()
	for i in POINTS.size() - 1:
		var p0: Vector2 = POINTS[maxi(i - 1, 0)]
		var p1: Vector2 = POINTS[i]
		var p2: Vector2 = POINTS[i + 1]
		var p3: Vector2 = POINTS[mini(i + 2, POINTS.size() - 1)]
		var n := maxi(2, int(p1.distance_to(p2) / 0.5))
		for k in n:
			var t := float(k) / n
			fine.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	fine.append(POINTS[POINTS.size() - 1])
	var run := PackedFloat32Array([0.0])
	for i in fine.size() - 1:
		run.append(run[i] + fine[i].distance_to(fine[i + 1]))
	var total := run[run.size() - 1]
	# Every STEP metres along it, pushed sideways by the meanders.
	_pts = PackedVector2Array()
	var j := 0
	var s := 0.0
	while true:
		while j < fine.size() - 2 and run[j + 1] < s:
			j += 1
		var t := clampf((s - run[j]) / maxf(run[j + 1] - run[j], 0.001), 0.0, 1.0)
		var q := fine[j].lerp(fine[j + 1], t)
		var dir := (fine[j + 1] - fine[j]).normalized()
		var fade := smoothstep(0.0, 25.0, s) * smoothstep(0.0, 30.0, total - s)
		_pts.append(q + Vector2(-dir.y, dir.x) * wander.get_noise_1d(s) * MEANDER * 1.4 * fade)
		if s >= total:
			break
		s = minf(s + STEP, total)
	_cum = PackedFloat32Array([0.0])
	for i in _pts.size() - 1:
		_cum.append(_cum[i] + _pts[i].distance_to(_pts[i + 1]))
	# The bands for nearest().
	var zmin := INF
	var zmax := -INF
	for q in _pts:
		zmin = minf(zmin, q.y)
		zmax = maxf(zmax, q.y)
	_band_z0 = zmin - NEAR_REACH
	var count := int(ceil((zmax - zmin + 2.0 * NEAR_REACH) / BUCKET))
	_bands.resize(count)
	for b in count:
		var lo := _band_z0 + b * BUCKET - NEAR_REACH
		var hi := _band_z0 + (b + 1) * BUCKET + NEAR_REACH
		var list := PackedInt32Array()
		for i in _pts.size() - 1:
			if maxf(_pts[i].y, _pts[i + 1].y) >= lo and minf(_pts[i].y, _pts[i + 1].y) <= hi:
				list.append(i)
		_bands[b] = list
