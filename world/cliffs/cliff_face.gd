extends Node3D

## The sea cliffs' rock face (world/cliffs/cliffs.gd makes this node): one
## continuous wall from the lip of the land down into the sea along
## world/cliffs/cliff_line.gd's edge, shaped like real coastal geology:
##
## - Bedding: layers (strata) of different rock, 1.5 to 7 m thick, dipping
##   gently along the coast. Hard beds stand out as ledges and overhangs and
##   break into blocks; soft ones weather back. How far each stands out
##   drifts slowly along the coast.
## - Joints: vertical cracks every 15 to 45 m, worn into gullies (some
##   leaning), with buttresses between them; smaller ones notch the lip.
## - The lip: the ground rolls over a rounded brow into the face.
## - The foot: the face flares out into the sea; sea caves at the waterline.
## - Where the creek goes over (world/cliffs/waterfall.gd) the lip is a
##   sharp brink and the face below is cut back behind the falling water,
##   and wet.
## - Sea stacks: a few pillars of the same layered rock standing off shore.
##
## Colour and texture are world/cliffs/cliff_face.gdshader's (the rock of
## the user's cliff scan, made to tile, textures/cliff_rock_tile*.png).
## Vertex colours carry what it needs: r = which bed (0..1), g = wetness,
## b = how far down the face (0 at the lip, 1 at the sea); UV.y is the
## height within the bedding (for its fine layering).
##
## Detail: within NEAR_RANGE of each piece of coast a vertex every 2 m
## along it and every metre down; beyond, every 6 m and 4 m. The pieces are
## built on worker threads while the scene loads.
##
## Coordinates: the crash site's (this node sits at its ground height, like
## cliffs.gd). "Out" is square to the coast, towards the sea (about -z).

const Line := preload("res://world/cliffs/cliff_line.gd")
const Terrain := preload("res://world/east_terrain.gd")
const SHADER := preload("res://world/cliffs/cliff_face.gdshader")
const ROCK_TEX := "res://world/cliffs/textures/cliff_rock_tile.png"
const ROCK_NRM := "res://world/cliffs/textures/cliff_rock_tile_normal.png"

## Metres of coast per drawn piece, and each detail's spacing (along the
## coast, down the face).
const PIECE := 60.0
const NEAR := Vector2(2.0, 1.0)
const FAR := Vector2(6.0, 4.0)
const NEAR_RANGE := 340.0
## The lip's rows (metres below the lip); the face's rows go on from the
## last of them, evenly, to UNDER metres below the sea.
const LIP_ROWS := [0.0, 0.12, 0.35, 0.7, 1.2, 1.9, 2.8, 4.0]
const FAR_LIP_ROWS := [0.0, 1.2, 4.0]
const UNDER := 6.0
## How far out from the edge line the face stands, on average, and never
## less than (the ground's own drop lies behind FLOOR).
const BASE := 2.6
const FLOOR := 0.6
## The bedding is laid out from Y_MAX down, in steps of 1 / LUT_RES metres.
const Y_MIN := -140.0
const Y_MAX := 160.0
const LUT_RES := 4.0

## Where the creek goes over (x along the coast), and the half-width of the
## cut-back rock behind it.
var fall_x := 240.0
var fall_half := 7.0
var seed := 5150

var _l_hard := PackedFloat32Array()
var _l_hash := PackedFloat32Array()
var _l_top := PackedFloat32Array()
var _l_block := PackedFloat32Array()
var _lut := PackedInt32Array()
var _gullies: Array = []  # [x, half-width, depth, lean]
var _caves: Array = []    # [x, half-width, height, depth]
var _faults: Array = []   # [x, throw (m)]
var _noise: FastNoiseLite
var _broad: FastNoiseLite
var _mat: ShaderMaterial
var _jobs: Array = []     # [x0, x1, spacing (Vector2), near]
var _results: Array = []
var _lock := Mutex.new()


func _ready() -> void:
	_plan()
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("rock_tex", load(ROCK_TEX))
	_mat.set_shader_parameter("rock_nrm", load(ROCK_NRM))
	_mat.set_shader_parameter("floor_tex", load("res://world/textures/forest_floor/color.jpg"))
	_mat.set_shader_parameter("sea_y", global_position.y + Line.SEA)
	_mat.set_shader_parameter("fall_x", fall_x)
	_tint(_mat)
	# The shared lookups build themselves on first use: do that here, not
	# on several threads at once.
	Line.edge_z(fall_x)
	Terrain.height(fall_x, -200.0)
	Terrain.height(600.0, -200.0)
	var x := Line.X0 - 20.0
	while x < Line.X1 + 20.0:
		var x1 := minf(x + PIECE, Line.X1 + 20.0)
		_jobs.append([x, x1, NEAR, true])
		_jobs.append([x, x1, FAR, false])
		x = x1
	_results.resize(_jobs.size())
	var task := WorkerThreadPool.add_group_task(_build_job, _jobs.size(), -1, true, "Cliff face")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in _jobs.size():
		var job: Array = _jobs[i]
		var arrays: Array = _results[i]
		# Drawing distances are measured from the node: stand it mid-piece.
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var mid := (v[0] + v[v.size() - 1]) * 0.5
		mid.y = 0.0
		for k in v.size():
			v[k] -= mid
		arrays[Mesh.ARRAY_VERTEX] = v
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "%s%d" % ["Face" if job[3] else "FaceFar", i / 2]
		mi.mesh = mesh
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if job[3]:
			mi.visibility_range_end = NEAR_RANGE
			mi.visibility_range_end_margin = 10.0
		else:
			mi.visibility_range_begin = NEAR_RANGE
			mi.visibility_range_begin_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mi.position = mid
		add_child(mi)
	_results.clear()
	_build_stacks()


func _build_job(i: int) -> void:
	var job: Array = _jobs[i]
	var arrays := _piece(job[0], job[1], job[2])
	_lock.lock()
	_results[i] = arrays
	_lock.unlock()


## Darkened with the day-night cycle like the rest of the world.
func _tint(m: ShaderMaterial) -> void:
	var clock := get_tree().get_first_node_in_group("day_night") if is_inside_tree() else null
	if clock and "_tinted" in clock:
		clock._tinted.append(m)


## The geology: the beds, the joints and the caves (all from the seed, so
## the same each time).
func _plan() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_noise = FastNoiseLite.new()
	_noise.seed = seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.16
	_noise.fractal_octaves = 3
	_broad = FastNoiseLite.new()
	_broad.seed = seed + 1
	_broad.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_broad.frequency = 0.012
	var y := Y_MAX
	var last_hard := 0.0
	while y > Y_MIN:
		var thick := rng.randf_range(2.0, 9.0)
		# Hard and soft beds alternate more often than not.
		var hard := rng.randf_range(-1.0, 1.0)
		if rng.randf() < 0.6:
			hard = -signf(last_hard) * rng.randf_range(0.3, 1.0)
		last_hard = hard
		_l_top.append(y)
		_l_hard.append(hard)
		_l_hash.append(rng.randf())
		_l_block.append(rng.randf_range(5.0, 14.0))
		y -= thick
	_lut.resize(int((Y_MAX - Y_MIN) * LUT_RES) + 1)
	var li := 0
	for k in _lut.size():
		var ky := Y_MAX - float(k) / LUT_RES
		while li + 1 < _l_top.size() and ky <= _l_top[li + 1]:
			li += 1
		_lut[k] = li
	var x := Line.X0 - 40.0
	while x < Line.X1 + 40.0:
		# Uneven: some close together, some far apart; narrow clefts and
		# wide, deep coves.
		x += lerpf(8.0, 75.0, pow(rng.randf(), 1.6))
		var big := pow(rng.randf(), 2.0)
		_gullies.append([x, lerpf(1.2, 9.0, big) * rng.randf_range(0.7, 1.3), lerpf(1.5, 10.0, big) * rng.randf_range(0.6, 1.2), rng.randf_range(-0.1, 0.1)])
		# Small joints between the big ones, notching the lip.
		if rng.randf() < 0.7:
			_gullies.append([x + rng.randf_range(5.0, 12.0), rng.randf_range(0.6, 1.4), rng.randf_range(0.8, 2.2), 0.0])
	# Faults: the beds on one side dropped or raised against the other,
	# most of them along a gully (where the rock broke).
	for g in _gullies:
		if float(g[1]) > 1.4 and rng.randf() < 0.3:
			_faults.append([float(g[0]), rng.randf_range(2.0, 12.0) * (1.0 if rng.randf() < 0.5 else -1.0)])
	var cx := Line.X0 + rng.randf_range(20.0, 90.0)
	while cx < Line.X1:
		if absf(cx - fall_x) > 25.0:
			_caves.append([cx, rng.randf_range(3.0, 9.0), rng.randf_range(5.0, 16.0), rng.randf_range(4.0, 9.0)])
		cx += rng.randf_range(50.0, 220.0)


## The bed at bedding height yb (its index).
func _layer_i(yb: float) -> int:
	var k := clampi(int((Y_MAX - yb) * LUT_RES), 0, _lut.size() - 1)
	return _lut[k]


## The beds aren't level: they're folded into long, gentle waves along the
## coast (a couple of hundred metres from crest to crest, rising and falling
## up to a dozen metres), tilt, wander, and step at the faults.
func _dip(x: float) -> float:
	var y := 0.006 * (x - 400.0) + 3.0 * _broad.get_noise_1d(x * 0.5 + 900.0)
	y += 13.0 * _broad.get_noise_1d(x * 0.35 + 300.0)
	for f in _faults:
		y += float(f[1]) * smoothstep(-1.5, 1.5, x - float(f[0]))
	return y


## How the cliffs' character changes along the coast: (how strongly the
## beds stand out 0..1, how far the face slopes out towards its foot 0..1).
func _character(x: float) -> Vector2:
	var a := clampf(_broad.get_noise_1d(x * 0.45 + 50.0) * 0.9 + 0.5, 0.0, 1.0)
	var b := clampf(_broad.get_noise_1d(x * 0.3 + 700.0) * 1.1 + 0.3, 0.0, 1.0)
	return Vector2(a, b)


static func _hash(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


static func _smax(a: float, b: float, k: float) -> float:
	return 0.5 * (a + b + sqrt((a - b) * (a - b) + k * k))


## How far the face stands out from the edge line at (x, y), `d` metres
## below the lip, before the lip's rounding. `gl`: the gullies near x.
func _raw(x: float, y: float, yb: float, d: float, gl: Array) -> float:
	var i := _layer_i(yb)
	var hard := _l_hard[i]
	# The bed: hard ones stand out, soft ones are worn back, each drifting
	# along the coast; hard ones broken into blocks.
	var drift := 0.55 + 0.9 * (_broad.get_noise_2d(x, float(i) * 37.0) * 0.5 + 0.5)
	var ch := _character(x)
	# Some stretches stand in bold steps, others are smoother; some lean
	# back into a steep slope rather than a sheer wall.
	var f := BASE + hard * lerpf(0.9, 3.4, ch.x) * drift + lerpf(0.03, 0.14, ch.y) * d
	if hard > 0.0:
		f += (_hash(float(i), floor((x + float(i) * 13.7) / _l_block[i])) - 0.5) * 1.1 * hard
	# Buttresses, and rough rock.
	f += 2.4 * _broad.get_noise_2d(x * 4.0, 500.0)
	# Rough rock, and big irregular bulges and hollows (so the face isn't
	# a straight wall between the beds).
	f += _noise.get_noise_2d(x, yb * 1.3) * 0.8
	f += _broad.get_noise_2d(x * 6.0, yb * 3.0) * 2.2
	# Joints worn into gullies (shallower at the lip).
	for g in gl:
		var u := (x - float(g[0]) - float(g[3]) * d) / float(g[1])
		if absf(u) < 3.0:
			f -= float(g[2]) * exp(-u * u) * (0.35 + 0.65 * smoothstep(0.0, 14.0, d))
	# Sea caves at the waterline.
	var sea_up := y - Line.SEA
	for c in _caves:
		var u := (x - float(c[0])) / float(c[1])
		var v := (sea_up + 1.0) / float(c[2])
		if absf(u) < 1.5 and v > -0.4 and v < 1.2:
			var r := sqrt(u * u + maxf(v, 0.0) * maxf(v, 0.0))
			f -= float(c[3]) * (1.0 - smoothstep(0.6, 1.0, r))
	# The foot flares out into the sea.
	f += 3.0 * (1.0 - smoothstep(-4.0, 10.0, sea_up))
	return f


## The face at (x, y): `m` how much of the waterfall's cut-back there is.
func _face(x: float, y: float, d: float, gl: Array, m: float) -> float:
	var yb := y + _dip(x)
	var f := _smax(_raw(x, y, yb, d, gl), FLOOR, 0.8)
	if m > 0.001:
		# Behind the falling water: worn smoother, close to the line.
		var behind := FLOOR + 0.3 + 0.5 * (_noise.get_noise_2d(x * 2.0, y * 1.5) * 0.5 + 0.5)
		f = lerpf(f, behind, m)
	return f


## Wetness: down the face behind and beside the waterfall, in its spray.
func _wet(x: float, d: float) -> float:
	var a := (x - fall_x) / (fall_half * 1.4)
	return clampf(exp(-a * a) * smoothstep(-0.5, 2.0, d) * 1.2, 0.0, 1.0)


## Square to the coast at x, towards the sea, smoothed over 20 m so the
## face doesn't fold in the tight coves.
static func _out(x: float) -> Vector2:
	var s := (Line.edge_z(x + 10.0) - Line.edge_z(x - 10.0)) / 20.0
	return Vector2(s, -1.0).normalized()


## The face from x0 to x1 at the given spacing: mesh arrays.
func _piece(x0: float, x1: float, spacing: Vector2) -> Array:
	var cols := maxi(1, int(round((x1 - x0) / spacing.x)))
	var bottom := Line.SEA - UNDER
	var lip_rows: Array = LIP_ROWS if spacing.y < 2.0 else FAR_LIP_ROWS
	var lip_d: float = lip_rows[-1]
	# The same number of rows in every column (the tallest's).
	var tops := PackedFloat32Array()
	var most := 0.0
	for c in cols + 1:
		var x := lerpf(x0, x1, float(c) / cols)
		var top := Terrain.height(x, Line.edge_z(x))
		tops.append(top)
		most = maxf(most, top - bottom)
	var lip_n := lip_rows.size() - 1
	var face_n := maxi(4, int(ceil((most - lip_d) / spacing.y)))
	var rows := lip_n + face_n + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in cols + 1:
		var x := lerpf(x0, x1, float(c) / cols)
		var e := Vector2(x, Line.edge_z(x))
		var out := _out(x)
		var top: float = tops[c]
		var total := top - bottom
		var gl: Array = []
		for g in _gullies:
			if absf(x - float(g[0])) < 3.0 * float(g[1]) + absf(float(g[3])) * total:
				gl.append(g)
		var a := (x - fall_x) / fall_half
		var m := exp(-a * a)
		var lip_f := _face(x, top - lip_d, lip_d, gl, m)
		for r in rows:
			var d: float
			if r < lip_n:
				d = lip_rows[r]
			else:
				d = lerpf(lip_d, total, float(r - lip_n) / face_n)
			var y := top - d
			var f: float
			if d < lip_d:
				# The lip: a rounded brow from the ground's edge out over
				# the drop; at the waterfall, a sharp brink.
				var s := d / lip_d
				# (The brow rolls over steeply; any jutting bed starts
				# below it, as a ledge.)
				var reach := minf(lip_f, 1.4)
				var brow := reach * (1.0 - pow(1.0 - s, 2.0)) - 0.05 * (1.0 - s)
				var brink := reach * s - 0.05 * (1.0 - s)
				f = lerpf(brow, brink, m)
			else:
				f = _face(x, y, d, gl, m)
			var p := e + out * f
			var yb := y + _dip(x)
			var li := _layer_i(yb)
			st.set_color(Color(_l_hash[li], _wet(x, d), clampf(d / maxf(total, 1.0), 0.0, 1.0), 1.0))
			st.set_uv(Vector2((_l_top[li] - yb) / 7.0, yb))
			st.add_vertex(Vector3(p.x, y, p.y))
	for c in cols:
		for r in rows - 1:
			var i := c * rows + r
			var j := i + rows
			# Facing out to sea (Godot's front faces wind clockwise as seen).
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(j)
			st.add_index(j)
			st.add_index(i + 1)
			st.add_index(j + 1)
	st.generate_normals()
	return st.commit_to_arrays()


## A few pillars of the same rock standing off the coast: [x, how far out
## from the edge, radius, top above the sea].
const STACKS := [[330.0, 46.0, 9.0, 52.0], [352.0, 72.0, 5.5, 31.0], [640.0, 58.0, 11.0, 70.0], [905.0, 40.0, 7.0, 44.0]]


func _build_stacks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	const SIDES := 20
	for s in STACKS:
		var sx: float = s[0]
		var centre := Vector2(sx, Line.edge_z(sx)) + _out(sx) * float(s[1])
		var radius: float = s[2]
		var top := Line.SEA + float(s[3])
		var bottom := Line.SEA - UNDER
		var rows := int(ceil((top - bottom) / 1.2))
		for r in rows + 1:
			var y := lerpf(top, bottom, float(r) / rows)
			var yb := y + _dip(sx)
			var li := _layer_i(yb)
			for a in SIDES + 1:
				var ang := TAU * float(a % SIDES) / SIDES
				# The same beds as the cliffs: hard ones stand out.
				var rr := radius * (1.0 + 0.18 * _broad.get_noise_2d(cos(ang) * 60.0 + sx, sin(ang) * 60.0))
				rr += _l_hard[li] * 0.5 + _noise.get_noise_2d(sx * 10.0 + ang * 9.0, yb) * 0.8
				rr += _broad.get_noise_2d(sx * 3.0 + ang * 40.0, yb * 4.0) * radius * 0.25
				rr += 2.5 * (1.0 - smoothstep(-4.0, 8.0, y - Line.SEA))
				# Narrower near the top (weathered).
				rr *= lerpf(0.72, 1.0, smoothstep(0.0, 12.0, top - y))
				var p := centre + Vector2(cos(ang), sin(ang)) * rr
				st.set_color(Color(_l_hash[li], 0.0, float(r) / rows, 1.0))
				st.set_uv(Vector2((_l_top[li] - yb) / 7.0, yb))
				st.add_vertex(Vector3(p.x, y, p.y))
		for r in rows:
			for a in SIDES:
				var i := base + r * (SIDES + 1) + a
				var j := i + SIDES + 1
				# Facing outwards (clockwise as seen from outside).
				for t in [i, j, i + 1, i + 1, j, j + 1]:
					st.add_index(t)
		# The top: a low dome (the shader greens what faces up).
		var cap := base + (rows + 1) * (SIDES + 1)
		st.set_color(Color(0.5, 0.0, 0.0, 1.0))
		st.set_uv(Vector2(0.0, top))
		st.add_vertex(Vector3(centre.x, top + radius * 0.2, centre.y))
		for a in SIDES:
			st.add_index(cap)
			st.add_index(base + a)
			st.add_index(base + a + 1)
		base = cap + 1
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "SeaStacks"
	mi.mesh = st.commit()
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
