@tool
class_name SeaCliffs
extends Node3D

## The sea cliffs on the west coast and the ocean below them: the
## user's cliff rock (models/cliff_rock*.glb) stacked in tiers down the drop
## along world/cliffs/cliff_line.gd's edge, an ocean to the horizon
## (ocean.gdshader), and a barrier just back from the edge so you can walk
## or ride right up to it but not over.
##
## Rock detail: the top tiers use the detailed rock (62k triangles) near the
## camera, a lighter one (18k) at middle distance and the light one (2.7k)
## far off, where the fog hides the difference; the deep tiers, always far
## below and in fog, use the middle and light ones. The rocks are gathered
## per STRETCH metres of coast, each drawn at once (MultiMesh).
##
## Axes: the crash site's (this node sits at its ground height, GROUND_Y).
## The rock model's rough face is its +Z; here it faces the sea (-Z).
## Built at runtime in _ready(); a saved scene holds only this node.

## Build it in the editor too (off: opening the crash site in the editor
## stays quick; it's always built in the game).
@export var preview_in_editor := false

const Line := preload("res://world/cliffs/cliff_line.gd")
const Terrain := preload("res://world/east_terrain.gd")
const ROCK_HI := "res://world/cliffs/models/cliff_rock_hi.glb"
const ROCK := "res://world/cliffs/models/cliff_rock.glb"
const ROCK_FAR := "res://world/cliffs/models/cliff_rock_far.glb"
const OCEAN_SHADER := preload("res://world/cliffs/ocean.gdshader")
const GROUND_MAT := "res://world/materials/ground.tres"

## The rock model's half-size (model units): across, up, deep.
const HALF := Vector3(0.95, 0.8, 0.66)

## Each rock's size (model units to metres), and how far apart they sit.
@export var rock_scale := 18.0
@export var spacing := 13.0
## How far each tier steps down and out to sea below the one above.
@export var tier_drop := 25.0
@export var tier_out := 6.0
## How far the top tier's highest crags stand above the ground at the edge.
@export var top_lift := -0.6
## How far past the edge the top tier's face stands.
@export var lip_out := 3.0
## Near the coast the fog thins (it ends at 90 m inland) so you can see down
## the cliffs and out to sea: fully by coast_fog_at metres from the edge,
## starting coast_fog_from metres back.
@export var coast_fog_end := 450.0
@export var coast_fog_begin := 50.0
@export var coast_fog_from := 90.0
@export var coast_fog_at := 25.0
@export var tiers := 4
@export var stretch := 60.0
## Detail distances: detailed rock within near_range, middle to mid_range.
@export var near_range := 45.0
@export var mid_range := 420.0
@export var far_range := 1800.0
## The barrier: how far back from the edge, and from x to x.
@export var barrier_back := 0.8
@export var barrier_from := 95.0
@export var barrier_to := 925.0
@export var seed := 9077

var _ocean_mat: ShaderMaterial
var _sky_told := false
var _env: Environment
var _fog := Vector2.ZERO   # the scene's own fog (begin, end)


func _ready() -> void:
	# In the editor it's only built when asked (it slows opening the scene).
	if Engine.is_editor_hint() and not preview_in_editor:
		return
	var meshes := [_first_mesh(ROCK_HI), _first_mesh(ROCK), _first_mesh(ROCK_FAR)]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var x := Line.X0
	while x < Line.X1:
		var x1 := minf(x + stretch, Line.X1)
		var rocks: Array = []   # per tier: [Transform3D]
		for t in tiers:
			rocks.append([])
		# Along the coast itself (steep stretches round the headlands get
		# as many rocks as the rest), each tier offset from the one above,
		# and filler rocks at odd heights between the tiers.
		var rx := x + spacing * 0.5
		while rx < x1:
			for t in tiers:
				(rocks[t] as Array).append(_rock(rx + rng.randf_range(-3.0, 3.0) + spacing * 0.45 * (t % 2), float(t) + rng.randf_range(-0.25, 0.25), rng))
			if rng.randf() < 0.6:
				var ft := rng.randf_range(0.5, tiers - 1.2)
				(rocks[clampi(roundi(ft), 0, tiers - 1)] as Array).append(_rock(rx + rng.randf_range(-6.0, 6.0), ft, rng))
			var sl := Line.slope(rx)
			rx += spacing * rng.randf_range(0.8, 1.1) / sqrt(1.0 + sl * sl)
		var node := Node3D.new()
		node.name = "Coast%d" % int(x)
		add_child(node)
		for t in tiers:
			var xfs: Array = rocks[t]
			if t < 2:
				node.add_child(_multimesh("Tier%dNear" % t, meshes[0], xfs, 0.0, near_range))
				node.add_child(_multimesh("Tier%dMid" % t, meshes[1], xfs, near_range, mid_range))
				node.add_child(_multimesh("Tier%dFar" % t, meshes[2], xfs, mid_range, far_range))
			else:
				node.add_child(_multimesh("Tier%dMid" % t, meshes[1], xfs, 0.0, mid_range))
				node.add_child(_multimesh("Tier%dFar" % t, meshes[2], xfs, mid_range, far_range))
		x = x1
	add_child(_ocean())
	_build_coast_ground()
	if not Engine.is_editor_hint():
		add_child(_barrier())


func _process(_delta: float) -> void:
	_coast_fog()
	# The ocean mirrors the sky and lies under the same sun.
	if _ocean_mat == null:
		return
	var w := get_world_3d()
	var env := w.environment if w else null
	var sky_mat := env.sky.sky_material as ShaderMaterial if env and env.sky else null
	if sky_mat == null:
		return
	if not _sky_told and not Engine.is_editor_hint():
		_sky_told = true
		# Below the horizon the sky paints the far sea, matching this one.
		sky_mat.set_shader_parameter("sea_below", 1.0)
	for k in [["sun_dir", "sun_dir"], ["top_color", "sky_top"], ["horizon_color", "sky_hor"]]:
		var v: Variant = sky_mat.get_shader_parameter(k[0])
		if v != null:
			_ocean_mat.set_shader_parameter(k[1], v)
	# The sea's wind is the clouds' wind: calm mornings, a glassier sea and
	# smaller swell; breezy afternoons, faster swirls, bigger swell, foam.
	var clouds := get_tree().current_scene.get_node_or_null("SkyClouds") if get_tree().current_scene else null
	if clouds and clouds.has_method("sea_wind"):
		var wv: Vector2 = clouds.sea_wind()
		_ocean_mat.set_shader_parameter("wind", wv)
		_ocean_mat.set_shader_parameter("sea_state", clampf(0.55 + 0.45 * wv.length(), 0.5, 1.4))


## Thin the fog near the coast (and put it back inland).
func _coast_fog() -> void:
	if Engine.is_editor_hint():
		return
	var cam := get_viewport().get_camera_3d()
	var w := get_world_3d()
	if cam == null or w == null or w.environment == null:
		return
	if _env != w.environment:
		_env = w.environment
		_fog = Vector2(_env.fog_depth_begin, _env.fog_depth_end)
	var p := cam.global_position
	var to_edge: float = -Line.past(p.x, p.z) if p.x > 90.0 else 999.0
	var k := 1.0 - smoothstep(coast_fog_at, coast_fog_from, to_edge)
	_env.fog_depth_begin = lerpf(_fog.x, coast_fog_begin, k)
	_env.fog_depth_end = lerpf(_fog.y, coast_fog_end, k)


## One rock: tier `t` (0 at the top) at about x, its rough face out to sea
## square to the coast there (so across a bay you see the faces).
func _rock(x: float, t: float, rng: RandomNumberGenerator) -> Transform3D:
	var edge := Line.edge_z(x)
	# Out to sea, square to the coast: the coast's tangent turned a quarter.
	var out := Vector2(Line.slope(x), -1.0).normalized()
	var top := Terrain.height(x, edge + 1.5) if x >= 100.0 else 0.0
	var s := rock_scale * rng.randf_range(0.75, 1.3)
	var sy := s * rng.randf_range(0.9, 1.3)
	var yaw := atan2(out.x, out.y) + rng.randf_range(-0.45, 0.45)
	# A little lean, so the rows don't line up.
	var lean := Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.08)) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12))
	var b := (Basis(Vector3.UP, yaw) * lean).scaled_local(Vector3(s, sy, s))
	# The top tier's ragged top lifted to stand at the lip, its face lip_out
	# metres out: the rocks bury the ground's own drop
	# (world/cliffs/cliff_line.gd), and their tops are the lip you look over.
	var y := top + top_lift - HALF.y * sy - t * tier_drop + rng.randf_range(-4.0, 3.0) * minf(t, 1.0)
	var reach := lip_out + t * tier_out + rng.randf_range(0.0, 4.0) - HALF.z * s
	var c := Vector2(x, edge) + out * reach
	return Transform3D(b, Vector3(c.x, y, c.y))


func _multimesh(n: String, mesh: Mesh, xfs: Array, from: float, to: float) -> MultiMeshInstance3D:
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
	mi.visibility_range_begin_margin = 5.0 if from > 0.0 else 0.0
	mi.visibility_range_end_margin = 5.0
	return mi


## The sea: a grid at sea level out to the horizon (9 km along the coast,
## 5 km out), fine where you can see the swell lift it (every 5 m near the
## coast in the middle stretch) and coarser further off, where the swell is
## too far away to see. The shader moves its points.
func _ocean() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Ocean"
	mi.mesh = _ocean_grid()
	mi.position = Vector3(0.0, Line.SEA, 0.0)
	_ocean_mat = ShaderMaterial.new()
	_ocean_mat.shader = OCEAN_SHADER
	_ocean_mat.set_shader_parameter("coast", _coast_map())
	_ocean_mat.set_shader_parameter("coast_x", COAST_X)
	_ocean_mat.set_shader_parameter("coast_z0", COAST_Z0)
	_ocean_mat.set_shader_parameter("coast_z_span", COAST_Z_SPAN)
	mi.material_override = _ocean_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Drawn however far its middle is (it's one big sheet).
	mi.extra_cull_margin = 4000.0
	return mi


## Grid lines from `from` to `to`: `step` apart between dense_a and dense_b,
## spreading out (each gap `grow` times the last) beyond them.
static func _grid_lines(from: float, to: float, dense_a: float, dense_b: float, step: float, grow: float) -> PackedFloat32Array:
	var lines := PackedFloat32Array()
	var x := dense_a
	while x < dense_b:
		lines.append(x)
		x += step
	lines.append(dense_b)
	var gap := step
	x = dense_b
	while x < to:
		gap *= grow
		x = minf(x + gap, to)
		lines.append(x)
	var before := PackedFloat32Array()
	gap = step
	x = dense_a
	while x > from:
		gap *= grow
		x = maxf(x - gap, from)
		before.append(x)
	before.reverse()
	before.append_array(lines)
	return before


func _ocean_grid() -> ArrayMesh:
	var xs := _grid_lines(-4100.0, 4900.0, -300.0, 1300.0, 5.0, 1.06)
	var zs := _grid_lines(-5174.0, -174.0, -900.0, -174.0, 5.0, 1.06)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(xs.size() * zs.size())
	normals.resize(verts.size())
	var i := 0
	for z in zs:
		for x in xs:
			verts[i] = Vector3(x, 0.0, z)
			normals[i] = Vector3.UP
			i += 1
	var idx := PackedInt32Array()
	var w := xs.size()
	for r in zs.size() - 1:
		for c in w - 1:
			var a := r * w + c
			# Clockwise from above (Godot's front faces).
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Room for the swell above and below.
	mesh.custom_aabb = AABB(Vector3(-4100.0, -8.0, -5174.0), Vector3(9000.0, 16.0, 5000.0))
	return mesh


## The coast for the ocean's shader (its surf and shallows): the edge's z
## every 2 m along x, from COAST_X.x to COAST_X.y.
const COAST_X := Vector2(-1000.0, 1800.0)
const COAST_Z0 := -400.0
const COAST_Z_SPAN := 400.0


func _coast_map() -> ImageTexture:
	var n := int((COAST_X.y - COAST_X.x) / 2.0)
	var img := Image.create(n, 1, false, Image.FORMAT_RF)
	for i in n:
		var x := lerpf(COAST_X.x, COAST_X.y, (float(i) + 0.5) / float(n))
		img.set_pixel(i, 0, Color((Line.edge_z(x) - COAST_Z0) / COAST_Z_SPAN, 0.0, 0.0))
	return ImageTexture.create_from_image(img)


## The coast's own fine ground: a ribbon along the edge, from STRIP_IN
## inland to STRIP_OUT out, on a 1 m grid (along the coast, and across it),
## at the true ground's height (level to the edge, then plunging), in the
## forest floor's material, with collision. In pieces of `stretch` metres.
func _build_coast_ground() -> void:
	var mat: Material = load(GROUND_MAT)
	var x := barrier_from - 5.0
	var end := barrier_to + 5.0
	var k := 0
	while x < end:
		var x1 := minf(x + stretch, end)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rows: Array = []
		var cx := x
		while true:
			var e := Vector2(cx, Line.edge_z(cx))
			var out := Vector2(Line.slope(cx), -1.0).normalized()
			var row: Array = []
			var o := -Line.STRIP_IN
			while o <= Line.STRIP_OUT + 0.01:
				var q := e + out * o
				# (The inland edge tucked under the coarse ground.)
				var tuck := Line.STRIP_TUCK if o < -Line.STRIP_IN + 0.5 else 0.0
				row.append(Vector3(q.x, Terrain.height(q.x, q.y) - tuck, q.y))
				o += 1.0
			rows.append(row)
			if cx >= x1:
				break
			cx = minf(cx + 1.0, x1)
		var n: int = (rows[0] as Array).size()
		var idx := 0
		for r in rows:
			for v: Vector3 in r:
				st.add_vertex(v)
		for i in rows.size() - 1:
			for j in n - 1:
				var a := i * n + j
				var b := a + 1
				var c := a + n
				var d := c + 1
				# Up-facing (as Godot winds front faces; the creek ground likewise).
				for t in [a, b, c, b, d, c]:
					st.add_index(t)
		st.generate_normals()
		var mesh := st.commit()
		var body := StaticBody3D.new()
		body.name = "CoastGround%d" % k
		body.add_to_group("grass_surface", true)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		body.add_child(mi)
		if not Engine.is_editor_hint():
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_trimesh_shape()
			body.add_child(cs)
		add_child(body)
		x = x1
		k += 1


## Walls just back from the edge, following it.
func _barrier() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "EdgeBarrier"
	var x := barrier_from
	# Short pieces, so they follow the curves of the bays.
	const SEG := 4.0
	while x < barrier_to:
		var xa := x
		var xb := minf(x + SEG, barrier_to)
		var a := Vector2(xa, Line.edge_z(xa) + barrier_back)
		var b := Vector2(xb, Line.edge_z(xb) + barrier_back)
		var mid := (a + b) * 0.5
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		# From below the sea up well above head height: the coarse ground
		# already slopes down just inside the edge, so a shallow wall could
		# be slid under.
		var h := Terrain.height(mid.x, mid.y)
		var bottom := Line.SEA - 10.0
		var top := h + 30.0
		box.size = Vector3(a.distance_to(b) + 0.6, top - bottom, 1.0)
		cs.shape = box
		cs.transform = Transform3D(Basis(Vector3.UP, -atan2(b.y - a.y, b.x - a.x)), Vector3(mid.x, (top + bottom) * 0.5, mid.y))
		body.add_child(cs)
		x = xb
	return body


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
