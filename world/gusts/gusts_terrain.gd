extends RefCounted

## The Gusts: open rolling hills east of the crash site, south of the creek,
## running down to sea cliffs on the south coast. One height field, shared
## by world/gusts/gusts.gd (ground mesh, collision, cliff face, barrier),
## world/gusts/gusts_fog.gd (the fog drifts downhill over it) and
## world/grass_field.gd (grass grows on it, via its height_source).
##
## Coordinates: the crash site's (heights above its flat ground). On the
## compass (ui/nav_compass) +x is north and +z east, so the Gusts lie
## towards +z of the crash site and the coast is towards -x.
##
## Shape: the ground climbs from the crash site's flat ground at the west
## edge (z = HILLS_Z0) up into broad swells to the east and north-east
## (about 50 m), in long ridges and valleys that run down towards the sea,
## then rolls down to a brow above the cliffs (edge_x), 30 to 60 m above
## the sea.
##
## West of the hills the same coast carries on under the crash site: a
## flat strip at the crash site's ground height, from its south edge
## (x = -100) down to the cliffs, as far west as the west coast's cliffs
## (world/cliffs/cliff_line.gd, about z = -240), where the coast turns
## to meet them. The Spire ruin stands on it.

## The area: x from X0 (out past the coast) to north_x(z), z from Z0 to Z1.
const X0 := -300.0
const X1 := 96.0
const Z0 := -230.0
const Z1 := 470.0
## Where the hills begin (the crash site's east edge).
const HILLS_Z0 := 96.0
## The flat strip's north edge (the crash site's south edge).
const STRIP_X1 := -100.0
## The sea, below the crash site's flat ground (as cliff_line.gd's SEA).
const SEA := -85.0
## Across the west edge (Z0 to Z0 + EDGE_BLEND) and the north edge (X1 -
## EDGE_BLEND to X1) the hills ease down to the neighbours' flat ground.
const EDGE_BLEND := 70.0

static var _swell: FastNoiseLite
static var _roll: FastNoiseLite
static var _bump: FastNoiseLite
static var _wobble: FastNoiseLite
static var _coves: FastNoiseLite


static func _setup() -> void:
	if _swell != null:
		return
	_swell = FastNoiseLite.new()
	_swell.seed = 1207
	_swell.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_swell.frequency = 0.0055
	_swell.fractal_octaves = 2
	_roll = FastNoiseLite.new()
	_roll.seed = 3341
	_roll.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_roll.frequency = 0.014
	_roll.fractal_octaves = 2
	_bump = FastNoiseLite.new()
	_bump.seed = 58
	_bump.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_bump.frequency = 0.045
	_wobble = FastNoiseLite.new()
	_wobble.seed = 7702
	_wobble.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_wobble.frequency = 0.008
	_coves = FastNoiseLite.new()
	_coves.seed = 515
	_coves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_coves.frequency = 0.035


## The coast: the x of the cliff edge at z, in broad bays and headlands
## with small coves between (land is where x > edge_x).
static func edge_x(z: float) -> float:
	_setup()
	var e := -205.0 + _wobble.get_noise_1d(z) * 32.0 + _coves.get_noise_1d(z) * 9.0
	# At the west end, swing out to meet the west coast's corner.
	return lerpf(e, -255.0, smoothstep(-150.0, Z0, z))


## The land's north edge at z: the hills run to X1, the strip under the
## crash site to STRIP_X1.
static func north_x(z: float) -> float:
	return X1 if z >= HILLS_Z0 else STRIP_X1


## Ground height at (x, z). Past the edge the ground drops away steeply
## (hidden behind the cliff face, which hangs from the edge).
static func height(x: float, z: float) -> float:
	_setup()
	var h := _hills(x, z)
	var past := edge_x(z) - x
	if past > 0.0:
		h -= past * 6.0
	return h


## How high the brow of the cliffs is at z (the ground at the edge).
static func lip(z: float) -> float:
	return _hills(edge_x(z), z)


## True on walkable land (inside the area, short of the edge by `margin`).
static func on_land(x: float, z: float, margin := 0.0) -> bool:
	return x > edge_x(z) + margin and x < north_x(z) and z > Z0 and z < Z1


## The downhill direction at (x, z) (unit, in xz), for the fog.
static func downhill(x: float, z: float) -> Vector2:
	const E := 3.0
	var g := Vector2(_hills(x + E, z) - _hills(x - E, z), _hills(x, z + E) - _hills(x, z - E))
	if g.length() < 0.0001:
		return Vector2(-1.0, 0.0)
	return -g.normalized()


static func _hills(x: float, z: float) -> float:
	# The broad climb: east, away from the crash site, and north.
	var east := smoothstep(HILLS_Z0, Z1 - 60.0, z)
	var north := smoothstep(-220.0, X1, x)
	var climb := 30.0 * pow(east, 0.8) + 10.0 * north
	# Swells, stretched north-south so their ridges and valleys run down
	# to the sea, with smaller rolls and bumps on them.
	var swell := (_swell.get_noise_2d(x * 0.55, z) * 0.5 + 0.5) * 22.0
	var roll := _roll.get_noise_2d(x * 0.8, z) * 5.5
	var bump := _bump.get_noise_2d(x, z) * 0.9
	var h := climb + swell * (0.35 + 0.65 * east) + roll + bump
	# Towards the coast the hills roll down to the brow of the cliffs.
	var from_edge := x - edge_x(z)
	var down := 1.0 - smoothstep(0.0, 110.0, from_edge)
	h = lerpf(h, h * 0.45 - 6.0, down * down * (3.0 - 2.0 * down))
	# A rounded brow right at the edge.
	h -= (1.0 - smoothstep(0.0, 6.0, from_edge)) * 1.5
	# Ease down to the neighbours' flat ground at the west and north edges.
	var west := smoothstep(HILLS_Z0, HILLS_Z0 + EDGE_BLEND, z)
	var top := 1.0 - smoothstep(X1 - EDGE_BLEND, X1, x)
	var keep := west * west * (3.0 - 2.0 * west) * top
	return h * keep
