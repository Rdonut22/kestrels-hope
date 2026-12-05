@tool
class_name Gusts
extends Node3D

## The Gusts: open rolling green hills east of the crash site, south of the
## creek, with soft painted fog drifting down them, ending in sea cliffs
## and the ocean on the south coast.
##
## - Ground: the hills (world/gusts/gusts_terrain.gd) as one mesh with
##   trimesh collision, its columns running from the cliff edge inland so
##   the ground meets the rock face exactly. Painted meadow greens
##   (gusts_ground.gdshader) and flowing grass (world/grass_field.gd).
## - Rock face: from the edge down into the sea, in beds of rock that stand
##   out as ledges or weather back, cut by gullies, flaring at the foot, in
##   the sea cliffs' own rock material (world/cliffs/cliff_face.gdshader).
## - Boulders at the cliffs' foot and a few sea stacks offshore (the
##   cliffs' rock models), and the ocean (world/cliffs/ocean.gdshader).
## - Fog: world/gusts/gusts_fog.gd.
## - A barrier just back from the edge.
##
## West of the hills the coast carries on under the crash site as a flat
## strip at its ground height (see gusts_terrain.gd).
##
## Coordinates: the crash site's; this node sits at its ground height
## (GROUND_Y), like world/cliffs/cliffs.gd. +x north, +z east; the coast
## faces south (-x). Built at runtime in _ready(); a saved scene holds only
## this node.

## Build it in the editor too (it's always built in the game).
@export var preview_in_editor := false
@export var grass := true
@export var fog := true
@export var seed := 4410

const Land := preload("res://world/gusts/gusts_terrain.gd")
const GROUND_SHADER := preload("res://world/gusts/gusts_ground.gdshader")
const FACE_SHADER := preload("res://world/cliffs/cliff_face.gdshader")
const OCEAN_SHADER := preload("res://world/cliffs/ocean.gdshader")
const FOG := preload("res://world/gusts/gusts_fog.gd")
const GRASS := preload("res://world/grass_field.gd")
const ROCK := "res://world/cliffs/models/cliff_rock.glb"
const ROCK_TEX := "res://world/cliffs/textures/cliff_rock_tile.png"
const ROCK_NRM := "res://world/cliffs/textures/cliff_rock_tile_normal.png"

## Spacing along the coast (z) for the ground's rows and the rock face.
const ROW := 3.0
## The ground's columns: metres inland of the edge (dense at the brow),
## then every COL metres to the north edge.
const BROW_COLS := [0.0, 0.5, 1.3, 2.4]
const COL := 3.0
## The rock face's rows: metres below the lip (the rounded brow), then
## every FACE_ROW metres to UNDER metres below the sea.
const LIP_ROWS := [0.0, 0.3, 0.8, 1.6, 2.7, 4.0]
const FACE_ROW := 2.0
const UNDER := 6.0

var _ocean_mat: ShaderMaterial
var _sky_told := false
## The rows along the coast: their z and their north end. Where the strip
## meets the hills (HILLS_Z0) there are two rows at the same z, so the
## ground steps from one north edge to the other without a sloping seam.
var _zs := PackedFloat32Array()
var _norths := PackedFloat32Array()


func _ready() -> void:
	if Engine.is_editor_hint() and not preview_in_editor:
		return
	var z := Land.Z0
	while z < Land.HILLS_Z0:
		_zs.append(z)
		_norths.append(Land.STRIP_X1)
		z += ROW
	_zs.append(Land.HILLS_Z0)
	_norths.append(Land.STRIP_X1)
	z = Land.HILLS_Z0
	while z < Land.Z1:
		_zs.append(z)
		_norths.append(Land.X1)
		z += ROW
	_zs.append(Land.Z1)
	_norths.append(Land.X1)
	_build_ground()
	_build_face()
	_build_rocks()
	add_child(_ocean())
	if grass:
		_build_grass()
	if fog:
		var f := Node3D.new()
		f.name = "Fog"
		f.set_script(FOG)
		add_child(f)
	if not Engine.is_editor_hint():
		add_child(_barrier())


func _process(_delta: float) -> void:
	# The ocean mirrors the sky and lies under the same sun (as cliffs.gd).
	if _ocean_mat == null:
		return
	var w := get_world_3d()
	var env := w.environment if w else null
	var sky_mat := env.sky.sky_material as ShaderMaterial if env and env.sky else null
	if sky_mat == null:
		return
	if not _sky_told and not Engine.is_editor_hint():
		_sky_told = true
		sky_mat.set_shader_parameter("sea_below", 1.0)
	for k in [["sun_dir", "sun_dir"], ["top_color", "sky_top"], ["horizon_color", "sky_hor"]]:
		var v: Variant = sky_mat.get_shader_parameter(k[0])
		if v != null:
			_ocean_mat.set_shader_parameter(k[1], v)


## How many columns a row needs: from the edge inland to its north end.
func _column_count(z: float, north: float) -> int:
	return BROW_COLS.size() + int(ceil((north - (Land.edge_x(z) + 4.0)) / COL)) + 1


func _build_ground() -> void:
	# Every row has the same number of columns (the edge moves, the north
	# edge doesn't): use the widest count and spread each row's evenly.
	var counts := 0
	for r in _zs.size():
		counts = maxi(counts, _column_count(_zs[r], _norths[r]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in _zs.size():
		var z := _zs[r]
		var e := Land.edge_x(z)
		for i in counts:
			var x: float
			if i < BROW_COLS.size():
				x = e + float(BROW_COLS[i])
			else:
				var u := float(i - BROW_COLS.size()) / float(counts - BROW_COLS.size() - 1)
				x = lerpf(e + 4.0, _norths[r], u)
			var y := Land.lip(z) if i == 0 else Land.height(x, z)
			st.add_vertex(Vector3(x, y, z))
	for r in _zs.size() - 1:
		for c in counts - 1:
			var a := r * counts + c
			# Rows run east (+z), columns north (+x): clockwise from above.
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + counts)
			st.add_index(a + 1)
			st.add_index(a + counts + 1)
			st.add_index(a + counts)
	st.generate_normals()
	var mesh := st.commit()
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.add_to_group("grass_surface", true)
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mi.material_override = mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "Collision"
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)


## How far the rock face stands out (towards the sea) from the edge line,
## d metres below the lip, at z.
func _out(d: float, z: float, beds: FastNoiseLite, joints: FastNoiseLite) -> float:
	var y := Land.lip(z) - d
	# The brow: rounding over into the face.
	var o := 1.8 * sqrt(clampf(d / 6.0, 0.0, 1.0))
	# Beds of rock, 2 to 6 m thick, dipping gently east: hard ones stand
	# out as ledges, soft ones weather back.
	var by := y + z * 0.04
	var bed := floorf(by / 4.0)
	var f := by / 4.0 - bed
	var hard_a := _hash(bed)
	var hard_b := _hash(bed + 1.0)
	var hard := lerpf(hard_a, hard_b, smoothstep(0.82, 1.0, f))
	o += (hard * 2.6 - 0.8 + beds.get_noise_2d(z * 0.6, bed * 7.0) * 1.1) * smoothstep(3.0, 8.0, d)
	# Gullies along the vertical joints.
	o -= smoothstep(0.35, 0.85, absf(joints.get_noise_1d(z))) * 3.2 * smoothstep(2.0, 10.0, d)
	# The foot flares out into the sea.
	o += maxf(Land.SEA + 10.0 - y, 0.0) * 0.55
	return o


func _hash(n: float) -> float:
	return fposmod(sin(n * 91.7 + float(seed)) * 43758.5453, 1.0)


func _build_face() -> void:
	var beds := FastNoiseLite.new()
	beds.seed = seed
	beds.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	beds.frequency = 0.05
	var joints := FastNoiseLite.new()
	joints.seed = seed + 7
	joints.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	joints.frequency = 0.045
	# Rows down the face: the same count everywhere, so the brow rows are
	# fixed and the rest spread from there to under the sea.
	var deepest := 0.0
	for z in _zs:
		deepest = maxf(deepest, Land.lip(z) - Land.SEA + UNDER)
	var n_face := int(ceil((deepest - float(LIP_ROWS[-1])) / FACE_ROW))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var per := LIP_ROWS.size() + n_face
	for z in _zs:
		var e := Land.edge_x(z)
		var lip := Land.lip(z)
		var total := lip - Land.SEA + UNDER
		for k in per:
			var d: float
			if k < LIP_ROWS.size():
				d = LIP_ROWS[k]
			else:
				d = lerpf(float(LIP_ROWS[-1]), total, float(k - LIP_ROWS.size() + 1) / float(n_face))
			var y := lip - d
			var o := 0.0 if k == 0 else maxf(_out(d, z, beds, joints), 0.15)
			var by := y + z * 0.04
			var bed_id := _hash(floorf(by / 4.0) + 3.0)
			var wet := 1.0 - smoothstep(Land.SEA + 1.0, Land.SEA + 5.0, y)
			st.set_color(Color(bed_id, wet, clampf(d / total, 0.0, 1.0)))
			st.set_uv(Vector2(z * 0.25, by))
			st.add_vertex(Vector3(e - o, y, z))
	for r in _zs.size() - 1:
		for k in per - 1:
			var a := r * per + k
			# Facing the sea (-x).
			st.add_index(a)
			st.add_index(a + per)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(a + per)
			st.add_index(a + per + 1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "RockFace"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = FACE_SHADER
	mat.set_shader_parameter("rock_tex", load(ROCK_TEX))
	mat.set_shader_parameter("rock_nrm", load(ROCK_NRM))
	mat.set_shader_parameter("floor_tex", load("res://world/textures/forest_floor/color.jpg"))
	mat.set_shader_parameter("sea_y", global_position.y + Land.SEA)
	# No waterfall on this coast.
	mat.set_shader_parameter("fall_x", 100000.0)
	var clock := get_tree().get_first_node_in_group("day_night") if is_inside_tree() else null
	if clock and "_tinted" in clock:
		clock._tinted.append(mat)
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "RockFaceBody"
	add_child(body)
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	body.add_child(cs)


## Boulders heaped along the cliffs' foot, and a few sea stacks offshore.
func _build_rocks() -> void:
	var mesh := _first_mesh(ROCK)
	if mesh == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 31
	var xfs: Array = []
	var z := Land.Z0 + rng.randf_range(2.0, 8.0)
	while z < Land.Z1:
		for k in rng.randi_range(1, 3):
			var zz := z + rng.randf_range(-4.0, 4.0)
			var s := rng.randf_range(3.0, 8.5)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
			var x := Land.edge_x(zz) - rng.randf_range(10.0, 24.0)
			xfs.append(Transform3D(b.scaled(Vector3(s, s * rng.randf_range(0.6, 1.1), s)), Vector3(x, Land.SEA - s * 0.25, zz)))
		z += rng.randf_range(6.0, 16.0)
	# Sea stacks: tall pillars standing off the coast.
	for k in 6:
		var sz := rng.randf_range(Land.Z0 + 30.0, Land.Z1 - 20.0)
		var w := rng.randf_range(7.0, 16.0)
		var h := rng.randf_range(18.0, 48.0)
		var x := Land.edge_x(sz) - rng.randf_range(40.0, 150.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		xfs.append(Transform3D(b.scaled(Vector3(w, h, w * rng.randf_range(0.7, 1.1))), Vector3(x, Land.SEA - 2.0, sz)))
		# A couple of broken-off rocks around each.
		for j in rng.randi_range(1, 3):
			var r := rng.randf_range(3.0, 7.0)
			xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * 0.8, r)),
				Vector3(x + rng.randf_range(-w * 1.6, w * 1.6), Land.SEA - r * 0.3, sz + rng.randf_range(-w * 1.6, w * 1.6))))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Rocks"
	mmi.multimesh = mm
	add_child(mmi)


func _first_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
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


func _ocean() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Ocean"
	# South of the coast: from the far south up to just under the cliffs,
	# and from the west sea's ocean (cliffs.gd ends at z = -174) east.
	var xs: PackedFloat32Array = SeaCliffs._grid_lines(-4000.0, -150.0, -420.0, -150.0, 5.0, 1.06)
	var zs: PackedFloat32Array = SeaCliffs._grid_lines(-174.0, 4200.0, -174.0, 700.0, 5.0, 1.06)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for z in zs:
		for x in xs:
			verts.append(Vector3(x, 0.0, z))
			normals.append(Vector3.UP)
	var idx := PackedInt32Array()
	var w := xs.size()
	for r in zs.size() - 1:
		for c in w - 1:
			var a := r * w + c
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4000.0, -8.0, -174.0), Vector3(3850.0, 16.0, 4374.0))
	mi.mesh = mesh
	mi.position = Vector3(0.0, Land.SEA, 0.0)
	_ocean_mat = ShaderMaterial.new()
	_ocean_mat.shader = OCEAN_SHADER
	# This coast runs east-west with the sea to the south: the shader's
	# coast map gives the edge's x for each z (coast_axis 1). Past the
	# Gusts' ends the "coast" is put far off (open sea, no surf).
	const N := 512
	var z0 := Land.Z0 - 60.0
	var z1 := Land.Z1 + 60.0
	var img := Image.create(N, 1, false, Image.FORMAT_RF)
	for i in N:
		var z := lerpf(z0, z1, (float(i) + 0.5) / float(N))
		var e := Land.edge_x(z) if z > Land.Z0 and z < Land.Z1 else 3000.0
		img.set_pixel(i, 0, Color(e, 0.0, 0.0))
	_ocean_mat.set_shader_parameter("coast", ImageTexture.create_from_image(img))
	_ocean_mat.set_shader_parameter("coast_axis", 1)
	_ocean_mat.set_shader_parameter("coast_x", Vector2(z0, z1))
	_ocean_mat.set_shader_parameter("coast_z0", 0.0)
	_ocean_mat.set_shader_parameter("coast_z_span", 1.0)
	mi.material_override = _ocean_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4000.0
	return mi


## Grass over the hills (world/grass_field.gd on this height field): thick
## everywhere on land, taller in the hollows, thinning at the brow.
func _build_grass() -> void:
	const SIZE := 710.0
	const PX := 355
	var centre := Vector2((Land.X0 + Land.X1) * 0.5, (Land.Z0 + Land.Z1) * 0.5)
	var img := Image.create(PX, PX, false, Image.FORMAT_RGB8)
	var tall := FastNoiseLite.new()
	tall.seed = seed + 3
	tall.frequency = 0.03
	for j in PX:
		for i in PX:
			# The map's x runs along the field's local x, its y along z.
			var x := centre.x - SIZE * 0.5 + (i + 0.5) * SIZE / PX
			var z := centre.y - SIZE * 0.5 + (j + 0.5) * SIZE / PX
			var dens := 0.0
			if Land.on_land(x, z, 1.2):
				dens = smoothstep(1.2, 6.0, x - Land.edge_x(z)) * (0.75 + 0.25 * smoothstep(-0.3, 0.4, tall.get_noise_2d(z, x)))
			var ht := clampf(0.45 + tall.get_noise_2d(x, z) * 0.6, 0.15, 1.0)
			img.set_pixel(i, j, Color(dens, ht, 0.0))
	var field := Node3D.new()
	field.name = "Grass"
	field.set_script(GRASS)
	field.set("density_map", ImageTexture.create_from_image(img))
	field.set("area_size", SIZE)
	field.set("height_source", Land)
	field.set("max_height", 1.1)
	field.set("density", 7.0)
	field.position = Vector3(centre.x, 0.0, centre.y)
	add_child(field)


## A barrier just back from the edge: walk right up to it, not over.
func _barrier() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Barrier"
	for i in range(0, _zs.size() - 1, 3):
		var za := _zs[i]
		var zb := _zs[mini(i + 3, _zs.size() - 1)]
		var a := Vector3(Land.edge_x(za) + 0.8, Land.lip(za), za)
		var b := Vector3(Land.edge_x(zb) + 0.8, Land.lip(zb), zb)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.0, 8.0, a.distance_to(b) + 0.6)
		cs.shape = box
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		cs.transform = Transform3D(Basis.looking_at(along, Vector3.UP), (a + b) * 0.5)
		body.add_child(cs)
	return body
