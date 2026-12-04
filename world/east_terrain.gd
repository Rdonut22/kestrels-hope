extends RefCounted

## Height of the ground east of the crash site (metres above the crash
## site's flat ground), shared by tools/build_scenes.gd, which builds the
## terrain mesh, its collision and the trees on it, and world/grass_field.gd,
## which grows grass on it. Flat up to the Great Ring's clearing, then gently
## rolling forest floor that rises towards the valley between the eastern
## mountains (around x = 930), its sides climbing into the foothills. The
## ground is levelled under the ruined greenhouse deep in the forest, and
## the creek's channel is cut through it (world/creek/creek_path.gd). To the
## north the land ends in sea cliffs (world/cliffs/cliff_line.gd).

const Creek := preload("res://world/creek/creek_path.gd")
const Cliff := preload("res://world/cliffs/cliff_line.gd")
const RING := Vector2(132.0, -16.0)
const VALLEY_X := 930.0
const VALLEY_Z := -16.0
## The ruined greenhouse (tools/build_scenes.gd _build_greenhouse): level
## ground within FLAT m of its centre, blending back out by BLEND.
const GREENHOUSE := Vector2(455.0, 14.5)
const GREENHOUSE_FLAT := 34.0
const GREENHOUSE_BLEND := 54.0

static var _hills: FastNoiseLite
static var _bumps: FastNoiseLite


static func height(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(GREENHOUSE)
	if d < GREENHOUSE_BLEND:
		var k := 1.0 - smoothstep(GREENHOUSE_FLAT, GREENHOUSE_BLEND, d)
		return lerpf(_raw_height(x, z), _raw_height(GREENHOUSE.x, GREENHOUSE.y), k)
	# The creek's channel (world/creek/creek_path.gd), and the sea cliffs
	# to the north (world/cliffs/cliff_line.gd).
	return Cliff.cut(x, z, Creek.carve(x, z, _raw_height(x, z)))


## The height for the terrain's coarse mesh and collision
## (tools/build_scenes.gd): the ground, dropped a little under the creek's
## own finer ground strip (world/creek/creek.gd), and under the coast's
## (world/cliffs/cliffs.gd), so it can't show through; under the coast's it
## falls away early (cliff_line.gd coarse_cut), behind the cliffs' rock face.
static func mesh_height(x: float, z: float) -> float:
	return Cliff.coarse_cut(x, z, height(x, z) - maxf(Creek.terrain_drop(x, z), Cliff.terrain_drop(x, z)))


static func _raw_height(x: float, z: float) -> float:
	if x < 100.0:
		return 0.0
	if _hills == null:
		_hills = FastNoiseLite.new()
		_hills.seed = 77
		_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_hills.frequency = 0.006
		_hills.fractal_octaves = 3
		_bumps = FastNoiseLite.new()
		_bumps.seed = 91
		_bumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_bumps.frequency = 0.03
	# Stay flat at the play area's old edge and round the ring.
	var blend := smoothstep(100.0, 175.0, x) * smoothstep(50.0, 85.0, Vector2(x, z).distance_to(RING))
	var rise := pow(smoothstep(230.0, VALLEY_X, x), 1.6) * 48.0 + maxf(x - VALLEY_X, 0.0) * 0.18
	var hills := (_hills.get_noise_2d(x, z) * 0.5 + 0.5) * (5.0 + 12.0 * smoothstep(450.0, VALLEY_X, x))
	var bumps := (_bumps.get_noise_2d(x, z) * 0.5 + 0.5) * 1.2
	# Towards the valley the ground climbs on either side of it.
	var funnel := pow(smoothstep(600.0, VALLEY_X + 120.0, x), 2.0) * smoothstep(55.0, 230.0, absf(z - VALLEY_Z)) * 45.0
	return blend * (rise + hills + bumps + funnel)
