@tool
class_name CreekBed
extends Node3D

## The creek east of the crash site: the user's forest creek bed (models/
## creek_bed.glb, its distant version creek_bed_far.glb) laid end to end
## down the channel world/east_terrain.gd cuts along world/creek/
## creek_path.gd's line, and (with_water) a ribbon of flowing
## water over it (creek_water.gdshader).
##
## Round the bed the creek has its own ground (a strip STRIP_HALF either
## side of the line, on a 1 m grid, in the forest floor's material, with
## collision): the terrain's 4 m mesh is too coarse for the channel, so it's
## dropped out of sight underneath (world/east_terrain.gd mesh_height). The
## strip leaves a gap down the middle where the bed lies.
##
## Along its banks, in patches that come and go independently on each side
## (_zone()): wet mud by the water, moss, plants (the shrubs, near and far
## versions) and rocks (low-poly stones made here, in the cliffs' rock
## material, mossy on top). The mud and moss are painted on the creek's
## ground through its vertex colours (world/forest_floor.gdshader's bank
## paint: r = mud, g = moss, b = wet, alpha 0).
##
## Each copy of the bed is nudged, turned a little, resized and sometimes
## flipped end for end so the repeats don't show. They're gathered into
## stretches of about STRETCH metres, each drawn at once (a MultiMesh): the
## detailed bed near the camera, the light one beyond NEAR_RANGE.
##
## Axes: the crash site's (its origin; this node sits at the site's ground
## height, GROUND_Y). The bed model's channel runs along its Z.
## Built at runtime in _ready(); a saved scene holds only this node.

## Build it in the editor too (off: opening the crash site in the editor
## stays quick; it's always built in the game).
@export var preview_in_editor := false

const Path := preload("res://world/creek/creek_path.gd")
const BED := "res://world/creek/models/creek_bed.glb"
const BED_FAR := "res://world/creek/models/creek_bed_far.glb"
const WATER_SHADER := preload("res://world/creek/creek_water.gdshader")
## Columns across the water ribbon (each vertex carries its depth).
const WATER_COLS := 8
const Terrain := preload("res://world/east_terrain.gd")
const Cliff := preload("res://world/cliffs/cliff_line.gd")
const GROUND_MAT := "res://world/materials/ground.tres"
const SHRUBS := ["res://world/shrubs/shrub_small.glb", "res://world/shrubs/shrub_medium.glb"]
const SHRUB_MAT := "res://world/shrubs/shrub_material.tres"
const SHRUBS_FAR := ["res://world/shrubs/shrub_small_far.glb", "res://world/shrubs/shrub_medium_far.glb"]
const ROCK_SHADER := preload("res://world/cliffs/cliff_face.gdshader")

## The bed model's size (model units): across, along, and the height of its
## channel floor above its middle.
const MODEL_WIDTH := 1.646
const MODEL_LENGTH := 1.9
const MODEL_FLOOR := -0.05
const MODEL_RIM := 0.15

## How wide the laid bed is (metres), and how far apart the copies are
## along the creek (they overlap).
@export var bed_width := 5.0
## Within this much of the line the strip dips out of sight under the bed;
## and its grid spacing.
@export var gap_half := 2.1
@export var ground_step := 1.0
@export var spacing := 4.0
## Metres of creek per drawn stretch.
@export var stretch := 40.0
## Within this distance of a stretch the detailed bed is drawn.
@export var near_range := 70.0
@export var far_range := 600.0
## The water ribbon's half-width: wide enough that its edges tuck under the
## banks.
## The flowing water.
@export var with_water := true
@export var water_half := 6.0
@export var water_step := 2.0
## How far the water stands above creek_path.gd's level (metres), so it
## fills the whole bed and its stones sit just under the surface.
@export var water_raise := Path.RAISE
@export var seed := 4021

var _built := false
## The banks' patches, the stone meshes and their material.
var _zones: FastNoiseLite
var _stones: Array[Mesh] = []
var _stone_mat: ShaderMaterial
var _shrubs: Array[Mesh] = []
var _shrubs_far: Array[Mesh] = []
## Within this distance the bank plants and stones are drawn (the plants'
## light versions out to far_range).
@export var dress_range := 90.0
## One material for all the water, told the sky's colours each frame.
var _water_mat: ShaderMaterial
## Rings spreading from Gana's legs while he wades: each [x, z, age (s),
## strength], newest first (RIPPLES of them, as the shader's `ripples`).
const RIPPLES := 8
const RIPPLE_LIFE := 2.6
var _ripples: Array = []
var _ripple_wait := 0.0


func _ready() -> void:
	# Gana finds the creek by this (player.gd: wading).
	add_to_group("creek")
	# In the editor it's only built when asked (it slows opening the scene).
	if Engine.is_editor_hint() and not preview_in_editor:
		return
	_build()


func _process(_delta: float) -> void:
	# The water mirrors the sky (and its colours through the day).
	if _water_mat == null:
		return
	var w := get_world_3d()
	var env := w.environment if w else null
	var sky_mat := env.sky.sky_material as ShaderMaterial if env and env.sky else null
	if sky_mat == null:
		return
	for k in [["sun_dir", "sun_dir"], ["top_color", "sky_top"], ["horizon_color", "sky_hor"]]:
		var v: Variant = sky_mat.get_shader_parameter(k[0])
		if v != null:
			_water_mat.set_shader_parameter(k[1], v)
	_wake(_delta)


## Rings on the water round whoever is wading in it (Gana): a new one every
## so often, more often (and stronger) while he moves; older ones spread out
## and fade.
func _wake(delta: float) -> void:
	for r in _ripples:
		r[2] += delta
	_ripples = _ripples.filter(func(r: Array) -> bool: return r[2] < RIPPLE_LIFE)
	var scene := get_tree().current_scene if is_inside_tree() else null
	var player := scene.get_node_or_null("Player") as CharacterBody3D if scene else null
	var wader := Vector4.ZERO
	if player and player.is_visible_in_tree():
		# The player's origin sits 1 m above its feet (its capsule's middle).
		var feet := player.global_position - Vector3(0.0, 1.0, 0.0)
		var depth := Path.wade_depth(to_local(feet))
		if depth > 0.03:
			var moving := Vector2(player.velocity.x, player.velocity.z).length()
			var strength := clampf(0.35 + moving * 0.18, 0.35, 1.0) * clampf(depth / 0.25, 0.4, 1.0)
			wader = Vector4(feet.x, feet.z, 0.45 + 0.08 * moving, strength)
			_ripple_wait -= delta
			if _ripple_wait <= 0.0:
				_ripples.push_front([feet.x, feet.z, 0.0, strength])
				_ripple_wait = 0.3 if moving > 0.5 else 1.1
	while _ripples.size() > RIPPLES:
		_ripples.pop_back()
	var packed: Array[Vector4] = []
	for i in RIPPLES:
		if i < _ripples.size():
			var r: Array = _ripples[i]
			packed.append(Vector4(r[0], r[1], r[2], r[3]))
		else:
			packed.append(Vector4(0.0, 0.0, RIPPLE_LIFE, 0.0))
	_water_mat.set_shader_parameter("ripples", packed)
	_water_mat.set_shader_parameter("wader", wader)


func _build() -> void:
	if _built:
		return
	_built = true
	var near := _first_mesh(BED)
	var far := _first_mesh(BED_FAR)
	_prepare_dressing()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var length := Path.length()
	var s0 := 0.0
	var k := 0
	while s0 < length:
		var s1 := minf(s0 + stretch, length)
		var xfs: Array[Transform3D] = []
		var s := s0 + spacing * 0.5
		while s < s1:
			var bp: Vector2 = Path.at(s)[0]
			if Cliff.past(bp.x, bp.y) < -4.0:
				xfs.append(_bed_transform(s, rng))
			s += spacing * rng.randf_range(0.85, 1.1)
		var centre: Vector2 = Path.at((s0 + s1) * 0.5)[0]
		var stretch_node := Node3D.new()
		stretch_node.name = "Stretch%d" % k
		add_child(stretch_node)
		if near:
			stretch_node.add_child(_multimesh("Bed", near, xfs, centre, 0.0, near_range))
		if far:
			stretch_node.add_child(_multimesh("BedFar", far, xfs, centre, near_range, far_range))
		# Its rocks are solid: each copy's shape from the light version.
		if far and not Engine.is_editor_hint() and not xfs.is_empty():
			stretch_node.add_child(_bed_collision(far, xfs))
		stretch_node.add_child(_ground(s0, s1, length))
		if with_water:
			stretch_node.add_child(_water(s0, s1))
		_dress(stretch_node, s0, s1, centre, rng)
		s0 = s1
		k += 1


## One copy of the bed, `s` metres downstream: on the channel floor, along
## the creek, a little off true.
func _bed_transform(s: float, rng: RandomNumberGenerator) -> Transform3D:
	var here: Array = Path.at(s)
	var p: Vector2 = here[0]
	var dir: Vector2 = here[1]
	var side := Vector2(-dir.y, dir.x)
	p += side * rng.randf_range(-0.35, 0.35)
	var yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.14, 0.14)
	if rng.randf() < 0.5:
		yaw += PI
	var sw := bed_width / MODEL_WIDTH * rng.randf_range(0.9, 1.1)
	var sl := spacing * 1.3 / MODEL_LENGTH * rng.randf_range(0.9, 1.1)
	var sh := sw * rng.randf_range(0.8, 1.0)
	var b := Basis(Vector3.UP, yaw).scaled_local(Vector3(sw, sh, sl))
	# On the channel floor, its rocks and moss standing just above it.
	var floor_y := Path.water(s) - Path.DEPTH
	return Transform3D(b, Vector3(p.x, floor_y + 0.06 - MODEL_FLOOR * sh, p.y))


## The creek's own ground from `s0` to `s1` metres downstream: the 1 m
## world grid's squares whose middles are within STRIP_HALF of the line
## (and nearest it in this stretch). Heights are the true ground's
## (world/east_terrain.gd), dipping out of sight under the bed. With
## collision.
func _ground(s0: float, s1: float, total: float) -> Node3D:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var s := s0
	while true:
		var p: Vector2 = Path.at(s)[0]
		lo = lo.min(p)
		hi = hi.max(p)
		if s >= s1:
			break
		s = minf(s + 2.0, s1)
	lo -= Vector2.ONE * (Path.STRIP_HALF + 1.0)
	hi += Vector2.ONE * (Path.STRIP_HALF + 1.0)
	var g := ground_step
	var i0 := floori(lo.x / g)
	var i1 := ceili(hi.x / g)
	var j0 := floori(lo.y / g)
	var j1 := ceili(hi.y / g)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index := {}
	var count := 0
	for j in range(j0, j1):
		for i in range(i0, i1):
			var c := Vector2((i + 0.5) * g, (j + 0.5) * g)
			var n := Path.nearest(c.x, c.y)
			var d: float = n[0]
			var at_s: float = n[1]
			if d > Path.STRIP_HALF:
				continue
			# Not past the cliff edge (world/cliffs/cliff_line.gd).
			if Cliff.past(c.x, c.y) > -1.0:
				continue
			# Each square belongs to the stretch it's nearest along.
			if at_s < s0 or (at_s >= s1 and s1 < total):
				continue
			var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var ids := []
			for k: Vector2i in corners:
				if not index.has(k):
					index[k] = count
					count += 1
					var x: float = k.x * g
					var z: float = k.y * g
					st.set_color(_paint(x, z))
					st.add_vertex(Vector3(x, _strip_height(x, z), z))
				ids.append(index[k])
			# Facing up: clockwise seen from above.
			for t in [0, 1, 2, 0, 2, 3]:
				st.add_index(ids[t])
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.add_to_group("grass_surface", true)
	if count == 0:
		return body
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = load(GROUND_MAT)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	return body


## How the banks are dressed `s` metres downstream on `side`: (mud, moss,
## plants, rocks), each 0..1, in patches tens of metres long.
func _zone(s: float, side: float) -> Vector4:
	var o := side * 400.0
	return Vector4(
		smoothstep(0.05, 0.35, _zones.get_noise_2d(s + o, 0.0)),
		smoothstep(0.0, 0.3, _zones.get_noise_2d(s + o, 90.0)),
		smoothstep(-0.05, 0.25, _zones.get_noise_2d(s + o, 180.0)),
		smoothstep(0.05, 0.35, _zones.get_noise_2d(s + o, 270.0)))


## The bank paint for the creek's ground at (x, z): mud from the water's
## edge up the bank in muddy stretches, moss on the bank in mossy ones, wet
## ground at the water's edge.
func _paint(x: float, z: float) -> Color:
	var n := Path.nearest(x, z)
	var d: float = n[0]
	var zn := _zone(n[1], n[3])
	var bank := Path.bank_out(n[1], n[3])
	var mud := zn.x * (1.0 - smoothstep(3.0, 3.5 + 0.5 * bank, d))
	var moss := zn.y * smoothstep(2.6, 3.4, d) * (1.0 - smoothstep(bank, bank + 2.0, d))
	var wet := 1.0 - smoothstep(2.4, 3.6, d)
	return Color(mud, moss, wet, 0.0)


func _prepare_dressing() -> void:
	_zones = FastNoiseLite.new()
	_zones.seed = seed + 5
	_zones.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_zones.frequency = 0.035
	for k in 3:
		_stones.append(_stone(seed + k))
	_stone_mat = ShaderMaterial.new()
	_stone_mat.shader = ROCK_SHADER
	_stone_mat.set_shader_parameter("rock_tex", load("res://world/cliffs/textures/cliff_rock_tile.png"))
	_stone_mat.set_shader_parameter("rock_nrm", load("res://world/cliffs/textures/cliff_rock_tile_normal.png"))
	_stone_mat.set_shader_parameter("floor_tex", load("res://world/textures/forest_floor/color.jpg"))
	_stone_mat.set_shader_parameter("tile", 2.5)
	_stone_mat.set_shader_parameter("tile_big", 7.0)
	_stone_mat.set_shader_parameter("sea_y", -1000.0)
	for p in SHRUBS:
		_shrubs.append(_first_mesh(p))
	for p in SHRUBS_FAR:
		_shrubs_far.append(_first_mesh(p))
	if not Engine.is_editor_hint():
		var clock := get_tree().get_first_node_in_group("day_night")
		if clock and "_tinted" in clock:
			clock._tinted.append(_stone_mat)


## A stone about 1 m across (to be scaled): a lumpy, flattened ball of
## about 80 faces, its colours set for the rock shader (a pale bed, dry, not
## the cliffs' lip).
func _stone(sd: int) -> Mesh:
	var noise := FastNoiseLite.new()
	noise.seed = sd
	noise.frequency = 1.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 6
	const SEGS := 9
	for r in RINGS + 1:
		var v := float(r) / RINGS
		var lat := PI * (v - 0.5)
		for a in SEGS + 1:
			var lon := TAU * float(a % SEGS) / SEGS
			var dir := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var rr := 0.5 * (1.0 + 0.35 * noise.get_noise_3dv(dir))
			var q := dir * rr * Vector3(1.0, 0.6, 0.85)
			# A flatter underside, sitting in the ground.
			q.y = maxf(q.y, -0.12)
			st.set_color(Color(0.62 + 0.1 * float(sd % 3), 0.0, 0.5, 1.0))
			st.set_uv(Vector2(0.0, q.y * 5.0))
			st.add_vertex(q)
	for r in RINGS:
		for a in SEGS:
			var i := r * (SEGS + 1) + a
			var j := i + SEGS + 1
			# Outward (clockwise seen from outside).
			for t in [i, i + 1, j, j, i + 1, j + 1]:
				st.add_index(t)
	st.generate_normals()
	return st.commit()


## The banks from `s0` to `s1` metres downstream: stones and plants where
## _zone() says, on both sides.
func _dress(node: Node3D, s0: float, s1: float, centre: Vector2, rng: RandomNumberGenerator) -> void:
	var stones: Array = [[], [], []]
	var plants: Array = [[], []]
	var s := s0
	while s < s1:
		for side: float in [-1.0, 1.0]:
			var zn := _zone(s, side)
			var here: Array = Path.at(s)
			var p: Vector2 = here[0]
			var dir: Vector2 = here[1]
			var across := Vector2(-dir.y, dir.x) * side
			var bank := Path.bank_out(s, side)
			if Cliff.past(p.x, p.y) > -3.0:
				continue
			# Stones: in rocky stretches clusters of them down to the
			# water's edge (some in it); a few anywhere.
			if rng.randf() < 0.08 + 0.6 * zn.w:
				for k in rng.randi_range(1, 2 + int(3.0 * zn.w)):
					var d := rng.randf_range(2.2, bank + 1.0)
					var q := p + across * d + dir * rng.randf_range(-1.0, 1.0)
					var size := rng.randf_range(0.25, 0.7) * (1.0 + 0.9 * zn.w * rng.randf())
					var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, TAU), rng.randf_range(-0.3, 0.3)))
					b = b.scaled_local(Vector3.ONE * size * rng.randf_range(0.8, 1.6))
					var y := Terrain.height(q.x, q.y) - size * 0.15
					(stones[rng.randi() % 3] as Array).append(Transform3D(b, Vector3(q.x, y, q.y)))
			# Plants: up the banks, in the leafy stretches (none in the mud).
			for k in (2 if rng.randf() < 0.9 * zn.z * (1.0 - 0.7 * zn.x) else 0):
				var d := rng.randf_range(3.6, bank + 2.5)
				var q := p + across * d + dir * rng.randf_range(-1.0, 1.0)
				var size := rng.randf_range(0.7, 1.4)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3.ONE * size)
				(plants[rng.randi() % 2] as Array).append(Transform3D(b, Vector3(q.x, Terrain.height(q.x, q.y) - 0.05, q.y)))
		s += 1.5
	for k in 3:
		var xfs: Array[Transform3D] = []
		xfs.assign(stones[k])
		if not xfs.is_empty():
			var mm := _multimesh("Stones%d" % k, _stones[k], xfs, centre, 0.0, dress_range)
			mm.material_override = _stone_mat
			node.add_child(mm)
	for k in 2:
		var xfs: Array[Transform3D] = []
		xfs.assign(plants[k])
		if xfs.is_empty():
			continue
		# (The forest's own shrub material: the models carry none.)
		var mat: Material = load(SHRUB_MAT)
		if _shrubs[k]:
			var mm := _multimesh("Plants%d" % k, _shrubs[k], xfs, centre, 0.0, dress_range)
			mm.material_override = mat
			node.add_child(mm)
		if _shrubs_far[k]:
			var mm := _multimesh("PlantsFar%d" % k, _shrubs_far[k], xfs, centre, dress_range, far_range * 0.5)
			mm.material_override = mat
			node.add_child(mm)


## The strip's height: the ground, dipping under the laid bed (within
## gap_half of the line) so the bed's own floor shows.
func _strip_height(x: float, z: float) -> float:
	var h := Terrain.height(x, z)
	var d: float = Path.nearest(x, z)[0]
	return h - 0.35 * (1.0 - smoothstep(gap_half - 0.6, gap_half + 0.2, d))


var _bed_shape: Shape3D


## One body with a copy of the bed's (light version's) surface for each
## laid copy.
func _bed_collision(mesh: Mesh, xfs: Array[Transform3D]) -> StaticBody3D:
	if _bed_shape == null:
		_bed_shape = mesh.create_trimesh_shape()
	var body := StaticBody3D.new()
	body.name = "BedCollision"
	for xf in xfs:
		var cs := CollisionShape3D.new()
		cs.shape = _bed_shape
		cs.transform = xf
		body.add_child(cs)
	return body


func _multimesh(n: String, mesh: Mesh, xfs: Array[Transform3D], centre: Vector2, from: float, to: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	# Placed at the group's middle, each one relative to it: Godot measures
	# the drawing distances from the node, not from what it draws.
	var mid := Vector3.ZERO
	for xf: Transform3D in xfs:
		mid += xf.origin
	mid /= maxf(xfs.size(), 1)
	for i in xfs.size():
		var xf: Transform3D = xfs[i]
		mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - mid))
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	mi.position = mid
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.visibility_range_begin_margin = 4.0 if from > 0.0 else 0.0
	mi.visibility_range_end_margin = 4.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	return mi


## The water from `s0` to `s1` metres downstream: a ribbon at the water's
## height, its UV.x across (0..1) and UV.y the distance downstream
## (metres), which the shader flows along.
func _water(s0: float, s1: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := s0
	var rows: Array = []
	var cols := WATER_COLS
	while true:
		var here: Array = Path.at(s)
		var p: Vector2 = here[0]
		var dir: Vector2 = here[1]
		var side := Vector2(-dir.y, dir.x) * water_half
		var y := Path.surface(s) + water_raise - Path.RAISE
		var row: Array = []
		for c in cols + 1:
			var u := float(c) / cols
			var q := p + side * (u * 2.0 - 1.0)
			# How deep the water is here (to the ground under it), for the
			# shader's clearness and its riffles over the shallows.
			var depth := clampf(y - _strip_height(q.x, q.y), 0.0, 1.0)
			row.append([Vector3(q.x, y, q.y), Vector2(u, s), depth])
		rows.append(row)
		if s >= s1:
			break
		# Finer over the brink, where it bends down.
		var step := water_step if s < Path.length() - Path.BRINK_RUN - 1.0 else 0.75
		s = minf(s + step, s1)
	for i in rows.size() - 1:
		for c in cols:
			var a: Array = rows[i]
			var b: Array = rows[i + 1]
			var quad := [a[c], a[c + 1], b[c + 1], b[c]]
			# Facing up (Godot's front faces wind clockwise seen from above).
			for idx in [0, 2, 1, 0, 3, 2]:
				var v: Array = quad[idx]
				st.set_uv(v[1])
				st.set_color(Color(v[2], 0.0, 0.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = st.commit()
	if _water_mat == null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = WATER_SHADER
	mi.material_override = _water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far_range
	return mi


func _first_mesh(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		found = mi.mesh
		break
	root.free()
	return found
