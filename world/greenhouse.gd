extends Node3D

## The ruined greenhouse in the east forest (tools/build_scenes.gd
## _build_greenhouse).
##
## The model (world/models/greenhouse) has a great round hole cut through
## the ceiling between the ground floor and the glass dome, and a stairwell
## notch along the inner wall (tools/greenhouse_interior.py, which also
## measured the numbers in interior.json). Built here, at run time:
##
##   - the cut's stone faces: the hole's rim, the stairwell's sides, the
##     caps on the inner arcade where the cut leaves it;
##   - a staircase of cantilevered stone steps round the inner wall from
##     the ground floor up to the upper floor, the walkway round the hole;
##   - iron railings along the stairs and round the walkway's edge;
##   - light shafts where the sun gets through the dome's missing glass,
##     following the sun through the day (world/day_night.gd), with dust;
##   - butterflies in the ground floor.
##
## The model's own material is replaced by a sharper one (the colour
## texture sharpened and lossless, anisotropic filtering).
##
## Interior coordinates: the model's frame in metres, heights from its
## lowest point (the Interior node undoes the model's scale and offset).

const MATERIAL := preload("res://world/models/greenhouse/greenhouse_material.tres")
const LAYOUT := "res://world/models/greenhouse/interior.json"
## Its stone: masonry, weathering and moss (keeping the model's own glass,
## lights and emblems from its colour texture).
const STONE_SHADER := preload("res://world/greenhouse_stone.gdshader")
## Ivy over the walls, inside and out, long since grown (world/vine_growth.gd).
## The six columns round the battery are wrapped in ivy (the user's ivy
## column, simplified: world/models/greenhouse/ivy_column.res).
const IVY_COLUMN := "res://world/models/greenhouse/ivy_column.res"
## The columns (interior frame: x, z) and their radius (metres), measured
## from the collision at head height.
const COLUMNS := [Vector2(7.08, -0.30), Vector2(4.48, 4.08), Vector2(-4.43, 4.42),
	Vector2(-7.13, -0.67), Vector2(-4.31, -5.58), Vector2(4.56, -5.86)]
const COLUMN_RADIUS := 1.55
## A massive old tree (the user's, simplified: world/models/greenhouse/
## old_tree.res) growing up from the ground floor just inside the rim of the
## hole, through it, its crown under the dome: where (interior frame, polar:
## angle in radians, distance from the axis), how tall and how wide (metres).
const OLD_TREE := "res://world/models/greenhouse/old_tree.res"
@export var tree_angle := 0.4
@export var tree_dist := 14.0
@export var tree_height := 31.0
@export var tree_width := 34.0
@export var tree_yaw := 0.0
## The floor's undergrowth: shrubs between the columns and the walls, how
## many, and the pollen drifting through the whole interior.
@export var undergrowth := 300
## How tall the undergrowth grows (metres): low enough to see over and
## look up past.
@export var undergrowth_height := Vector2(0.45, 1.0)
## No forest grass inside the walls (metres from the middle).
const NO_GRASS_RADIUS := 24.0
## Mossy old stumps and fallen logs on the floor (the user's scan).
@export var stumps := 9
const STUMP := "res://world/models/greenhouse/mossy_stump.res"
@export var pollen := 700
@export var ivy_vines := 120
@export var ivy_inside := 30
@export var ivy_plants := 80

## How many light shafts (the largest gaps in the glass), how wide they
## look relative to their gap, and how bright.
@export var shaft_count := 14
@export var shaft_width := 0.75
@export_range(0.0, 1.0) var shaft_strength := 0.3
@export var butterfly_count := 14
const RAIL_HEIGHT := 1.05
const STAIR_THICK := 0.32

var _L: Dictionary
var _interior: Node3D
var _stone: ShaderMaterial
var _model_mat: ShaderMaterial
var _iron: StandardMaterial3D
var _shafts: Array = []   # [MeshInstance3D, CPUParticles3D, gap point, outward normal, size]
var _shaft_mat: ShaderMaterial
## Materials that change between day and night (_update_shafts): the shafts'
## dust, the pollen and the undergrowth.
var _dust_mat: StandardMaterial3D
var _pollen_mat: StandardMaterial3D
var _shrub_mat: StandardMaterial3D
## Towards the moon (the scene's Moon light, tools/build_scenes.gd), in the
## world.
const MOON_TOWARDS := Vector3(-0.8, 0.5, 0.35)
const MOON_COLOUR := Color(0.55, 0.66, 1.0)
const SHRUB_DAY := Color(0.78, 1.0, 0.72)
const SHRUB_NIGHT := Color(0.42, 0.52, 0.5)
var _clock: Node
var _t := 0.0


func _ready() -> void:
	# No forest grass growing up through the floor (world/grass_field.gd).
	add_to_group("no_grass")
	set_meta("no_grass_radius", NO_GRASS_RADIUS)
	_make_stone()
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _model_mat
	_add_ivy()
	var f := FileAccess.open(LAYOUT, FileAccess.READ)
	if f == null:
		return
	_L = JSON.parse_string(f.get_as_text())
	var sc: float = _L["scale"]
	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.scale = Vector3.ONE / sc
	_interior.position = Vector3(0, float(_L["y0"]) / sc, 0)
	add_child(_interior)
	_make_materials()
	_build_cut_faces()
	_build_stairs()
	_build_railings()
	_hollow_tower.call_deferred()
	_build_shafts()
	_build_butterflies()
	_build_ivy_columns()
	_build_old_tree()
	_build_pollen()
	_build_undergrowth.call_deferred()
	_build_stumps.call_deferred()


# ------------------------------------------------------------------ helpers

static func _polar(r: float, a: float, y: float) -> Vector3:
	return Vector3(r * cos(a), y, r * sin(a))


## The model's material: the stone shader, given the model's own textures
## (for its glass, lights and emblems), the building's axis and its foot.
func _make_stone() -> void:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_model_mat = ShaderMaterial.new()
	_model_mat.shader = STONE_SHADER
	_model_mat.set_shader_parameter("baked_albedo", MATERIAL.albedo_texture)
	_model_mat.set_shader_parameter("baked_normal", MATERIAL.normal_texture)
	_model_mat.set_shader_parameter("moss_tex", load("res://world/models/greenhouse/moss_albedo.jpg"))
	var c := box.get_center()
	_model_mat.set_shader_parameter("centre", Vector2(c.x, c.z))
	# The model sits sunk into the ground (build_scenes GREENHOUSE_SINK).
	_model_mat.set_shader_parameter("ground_y", box.position.y + 1.2)


## Ivy grown over the whole building (the ship's ivy, world/vine_growth.gd,
## fully grown): climbing from its foot, hanging from its ledges, in through
## the arches; small plants round its foot.
func _add_ivy() -> void:
	if Engine.is_editor_hint() or ivy_vines <= 0:
		return
	var ivy := Node3D.new()
	ivy.set_script(preload("res://world/vine_growth.gd"))
	ivy.name = "Ivy"
	# Built in world space (the greenhouse itself is scaled).
	ivy.top_level = true
	ivy.set("ship_path", NodePath(".."))
	ivy.set("bounds_path", NodePath("../Model"))
	ivy.set("id_prefix", "gh_")
	ivy.set("seed", 3131)
	ivy.set("outside_vines", ivy_vines)
	ivy.set("inside_vines", ivy_inside)
	ivy.set("plants", ivy_plants)
	ivy.set("length_scale", 2.4)
	ivy.set("fixed_age", 400.0)
	ivy.set("merge_groups", 25)
	ivy.set("cast_shadows", false)
	ivy.set("draw_distance", 260.0)
	add_child(ivy)
	ivy.global_transform = Transform3D.IDENTITY


func _make_materials() -> void:
	# The stairs and cut faces: the same stone, all of it stone.
	_stone = _model_mat.duplicate() as ShaderMaterial
	_stone.set_shader_parameter("baked_strength", 0.0)
	_iron = StandardMaterial3D.new()
	_iron.albedo_color = Color(0.16, 0.12, 0.09)
	_iron.metallic = 0.6
	_iron.roughness = 0.55


func _mesh_node(st: SurfaceTool, name: String, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = mat
	_interior.add_child(mi)
	return mi


## A quad, both sides drawn by the material (cull disabled).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a, b, c, a, c, d]:
		st.add_vertex(p)


## A solid of trimesh faces for collision (both sides).
func _collider(faces: PackedVector3Array, name: String) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = name
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	_interior.add_child(body)


static func _face_quad(f: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	f.append_array(PackedVector3Array([a, b, c, a, c, d]))


# ------------------------------------------------------------------ cut faces

## Close the cut: the hole's rim (a stone band from the slab's underside to
## its top), the stairwell's sides and outer face, caps on the arcade.
func _build_cut_faces() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hole: Dictionary = _L["hole"]
	var R: float = hole["radius"]
	var rim: Array = hole["rim"]
	var n0: float = _L["notch"]["from"]
	var n1: float = _L["notch"]["to"]
	var n := rim.size()
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		if _in_notch(a0, n0, n1) and _in_notch(a1, n0, n1):
			continue
		var r0: Variant = rim[k]
		var r1: Variant = rim[(k + 1) % n]
		if r0 == null or r1 == null:
			continue
		_quad(st, _polar(R, a0, r0[0]), _polar(R, a1, r1[0]), _polar(R, a1, r1[1]), _polar(R, a0, r0[1]))
	# The stairwell's two sides (radial faces) and its outer face.
	var edges: Array = _L["notch"]["edges"]
	for side in 2:
		var a: float = [n0, n1][side]
		var row: Array = edges[side]
		for i in row.size() - 1:
			var p: Array = row[i]
			var q: Array = row[i + 1]
			if p[1] == null or q[1] == null:
				continue
			_quad(st, _polar(p[0], a, p[1]), _polar(q[0], a, q[1]), _polar(q[0], a, q[2]), _polar(p[0], a, p[2]))
	var rw: float = _L["notch"]["r_wall"]
	var y_low: float = float(hole["y_cut"]) - 1.5
	var steps := 24
	for i in steps:
		var a0 := lerpf(n0, n1, float(i) / steps)
		var a1 := lerpf(n0, n1, float(i + 1) / steps)
		_quad(st, _polar(rw, a0, y_low), _polar(rw, a1, y_low), _polar(rw, a1, 18.05), _polar(rw, a0, 18.05))
	# Caps where the cut crosses the inner arcade.
	var cop: Array = _L["coping"]
	var y: float = hole["y_cut"]
	for k in cop.size():
		var c0: Variant = cop[k]
		var c1: Variant = cop[(k + 1) % cop.size()]
		if c0 == null or c1 == null:
			continue
		var a0 := TAU * k / cop.size()
		var a1 := TAU * (k + 1) / cop.size()
		_quad(st, _polar(c0[0], a0, y), _polar(c1[0], a1, y), _polar(c1[1], a1, y), _polar(c0[1], a0, y))
	var mi := _mesh_node(st, "CutFaces", _stone)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _in_notch(a: float, n0: float, n1: float) -> bool:
	a = fposmod(a, TAU)
	return a > fposmod(n0, TAU) and a < fposmod(n1, TAU)


# ------------------------------------------------------------------ stairs

## The staircase's plan: straight flights up round the inner wall, each a
## chord of the circle, with a flat landing at every turn (a curving ramp of
## fanned steps hugging the wall made you turn the whole way up). Returns
## the flights in order, each {from, to (centre line, Vector3 with heights),
## dir (unit, horizontal), out (horizontal, towards the wall), steps}, and
## the landings, each {at (centre, top height), dir (along the bisector),
## out}.
const STAIR_FLIGHTS := 4
const STAIR_LANDING := 2.4    # metres along the stair
const STAIR_EXTRA := 0.9      # the slabs run on into the wall behind them
func _stair_plan() -> Dictionary:
	var s: Dictionary = _L["stair"]
	var a0: float = s["start"]
	var a1: float = s["end"]
	var w: float = s["width"]
	var rm: float = float(s["r_outer"]) - w * 0.5
	var y0: float = s["y0"]
	var y1: float = s["y1"]
	var n := STAIR_FLIGHTS
	var c := []
	for i in n + 1:
		c.append(_polar(rm, lerpf(a0, a1, float(i) / n), lerpf(y0, y1, float(i) / n)))
	var dirs := []
	for i in n:
		var d: Vector3 = (c[i + 1] as Vector3) - (c[i] as Vector3)
		dirs.append(Vector3(d.x, 0.0, d.z).normalized())
	var flights := []
	for i in n:
		var d: Vector3 = dirs[i]
		var from: Vector3 = c[i]
		var to: Vector3 = c[i + 1]
		if i > 0:
			from += d * STAIR_LANDING * 0.5
		if i < n - 1:
			to -= d * STAIR_LANDING * 0.5
		var mid := (from + to) * 0.5
		var out := d.cross(Vector3.UP)
		if out.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
			out = -out
		var steps := maxi(1, roundi((to.y - from.y) / 0.235))
		flights.append({"from": from, "to": to, "dir": d, "out": out, "steps": steps})
	var landings := []
	for i in range(1, n):
		var d: Vector3 = ((dirs[i - 1] as Vector3) + (dirs[i] as Vector3)).normalized()
		var out := d.cross(Vector3.UP)
		var at: Vector3 = c[i]
		if out.dot(Vector3(at.x, 0.0, at.z)) < 0.0:
			out = -out
		landings.append({"at": at, "dir": d, "out": out})
	return {"flights": flights, "landings": landings, "width": w}


## A slab: centred at `centre` (top at its y), `length` along `dir`, from
## `inner` metres inside the centre line to `outer` outside it (towards
## `out`), `thick` deep.
static func _slab(centre: Vector3, dir: Vector3, out: Vector3, length: float, inner: float, outer: float, thick: float) -> Transform3D:
	var b := Basis(out * (inner + outer), Vector3.UP * thick, dir * length)
	return Transform3D(b, centre + out * (outer - inner) * 0.5 - Vector3.UP * thick * 0.5)


## Stone stairs: straight flights of cantilevered steps round the inner
## wall, from the ground floor to the upper floor, with a landing at each
## turn and one onto the walkway (_stair_plan). Each flight has a solid
## stone stringer under it. Walked on as smooth ramps (the player has no
## step-up).
func _build_stairs() -> void:
	var s: Dictionary = _L["stair"]
	var plan := _stair_plan()
	var w: float = plan["width"]
	var half := w * 0.5
	var y1: float = s["y1"]
	var a1: float = s["end"]
	var n1: float = _L["notch"]["to"]
	var xfs: Array[Transform3D] = []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var depth := 0.6
	for f in plan["flights"]:
		var from: Vector3 = f["from"]
		var to: Vector3 = f["to"]
		var d: Vector3 = f["dir"]
		var out: Vector3 = f["out"]
		var n: int = f["steps"]
		var run := Vector2(to.x - from.x, to.z - from.z).length()
		var tread := run / n
		var rise := (to.y - from.y) / n
		for k in n:
			var at := from + d * tread * (k + 0.5)
			at.y = from.y + rise * (k + 1)
			xfs.append(_slab(at, d, out, tread * 1.04, half, half + STAIR_EXTRA, STAIR_THICK))
		# The stringer under the flight: its sloping underside and its open
		# (inner) side, from the underside up under the steps' noses.
		var lo0 := maxf(from.y - depth, float(s["y0"]) - 0.05)
		var lo1 := to.y - depth
		var hi0 := from.y
		var hi1 := to.y - rise * 0.5
		var in0 := from - out * half
		var in1 := to - out * half
		var ou0 := from + out * (half + STAIR_EXTRA)
		var ou1 := to + out * (half + STAIR_EXTRA)
		_quad(st, Vector3(in0.x, lo0, in0.z), Vector3(ou0.x, lo0, ou0.z), Vector3(ou1.x, lo1, ou1.z), Vector3(in1.x, lo1, in1.z))
		_quad(st, Vector3(in0.x, lo0, in0.z), Vector3(in1.x, lo1, in1.z), Vector3(in1.x, hi1, in1.z), Vector3(in0.x, hi0, in0.z))
		# Walked on as a ramp from the foot of the flight (one tread out
		# along the floor for the first) to its top.
		var foot := from - d * (tread if from.y <= float(s["y0"]) + 0.01 else 0.0)
		var p0 := foot - out * half
		var p1 := foot + out * half
		var p2 := to + out * half
		var p3 := to - out * half
		_face_quad(faces, Vector3(p0.x, from.y, p0.z), Vector3(p1.x, from.y, p1.z), Vector3(p2.x, to.y, p2.z), Vector3(p3.x, to.y, p3.z))
	# The landings: thick stone platforms, a little wider than the stair.
	for l in plan["landings"]:
		var at: Vector3 = l["at"]
		var d: Vector3 = l["dir"]
		var out: Vector3 = l["out"]
		xfs.append(_slab(at, d, out, STAIR_LANDING + 0.3, half + 0.1, half + STAIR_EXTRA, STAIR_THICK + 0.35))
		var c0 := at - d * (STAIR_LANDING * 0.5 + 0.15) - out * half
		var c1 := at - d * (STAIR_LANDING * 0.5 + 0.15) + out * half
		var c2 := at + d * (STAIR_LANDING * 0.5 + 0.15) + out * half
		var c3 := at + d * (STAIR_LANDING * 0.5 + 0.15) - out * half
		_face_quad(faces, c0, c1, c2, c3)
	# The top landing: from the last step onto the walkway.
	var rm: float = float(s["r_outer"]) - half
	var la := (a1 + n1) * 0.5 + 0.004
	var lb := Basis(Vector3.UP, -la).scaled(Vector3(w + 0.4, STAIR_THICK, rm * (n1 - a1 + 0.02)))
	xfs.append(Transform3D(lb, _polar(rm + 0.2, la, y1 - STAIR_THICK * 0.5)))
	_face_quad(faces, _polar(rm - half, a1 - 0.001, y1), _polar(rm + half, a1 - 0.001, y1), _polar(rm + half, n1 + 0.02, y1), _polar(rm - half, n1 + 0.02, y1))
	var box := BoxMesh.new()
	box.size = Vector3(1, 1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Stairs"
	mmi.multimesh = mm
	mmi.material_override = _stone
	_interior.add_child(mmi)
	_mesh_node(st, "Flight", _stone)
	_collider(faces, "StairRamp")


# ------------------------------------------------------------------ railings

## Iron railings: up the stairs' open side, round the walkway's edge over
## the hole, and across the stairwell's two ends. Each also a low wall for
## collision.
func _build_railings() -> void:
	var s: Dictionary = _L["stair"]
	var a0: float = s["start"]
	var a1: float = s["end"]
	var ri: float = float(s["r_outer"]) - float(s["width"]) + 0.08
	var n0: float = _L["notch"]["from"]
	var n1: float = _L["notch"]["to"]
	var R: float = float(_L["hole"]["radius"]) - 0.25
	var rw: float = _L["notch"]["r_wall"]
	var walk_y := 18.05
	var runs := []   # each: an Array of [Vector3 foot]
	# Up the stairs: along each flight's open (inner) side and across each
	# landing's.
	var plan := _stair_plan()
	var in_off := float(plan["width"]) * 0.5 - 0.08
	var stair := []
	for f in plan["flights"]:
		var from: Vector3 = f["from"]
		var to: Vector3 = f["to"]
		var d: Vector3 = f["dir"]
		var out: Vector3 = f["out"]
		if from.y <= float(s["y0"]) + 0.01:
			from -= d * 0.3
		stair.append(from - out * in_off)
		stair.append(to - out * in_off)
	stair.append(_polar(ri, a1, walk_y))
	runs.append(stair)
	var n := 0
	# Round the hole's edge, from the stairwell's top end round to its
	# bottom end.
	var arc := []
	var span := fposmod(n0 - n1, TAU)
	n = 120
	for i in n + 1:
		arc.append(_polar(R, n1 + span * i / n, walk_y))
	runs.append(arc)
	# Across the stairwell's lower end (a drop to the stairs below), and its
	# upper end from the hole to the stairs' rail.
	runs.append([_polar(R, n0, walk_y), _polar(rw, n0, walk_y)])
	runs.append([_polar(R, n1, walk_y), _polar(ri, n1, walk_y)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for run in runs:
		var pts: Array = run
		var since := 99.0
		for i in pts.size():
			var p: Vector3 = pts[i]
			if i > 0:
				var q: Vector3 = pts[i - 1]
				since += p.distance_to(q)
				# Top rail and a lower rail, square bars.
				for h in [RAIL_HEIGHT, RAIL_HEIGHT * 0.45]:
					_bar(st, q + Vector3.UP * h, p + Vector3.UP * h, 0.05)
				_face_quad(faces, q, p, p + Vector3.UP * (RAIL_HEIGHT + 0.1), q + Vector3.UP * (RAIL_HEIGHT + 0.1))
			# Posts every 1.6 m and at the ends.
			if since >= 1.6 or i == 0 or i == pts.size() - 1:
				_bar(st, p, p + Vector3.UP * (RAIL_HEIGHT + 0.06), 0.045)
				since = 0.0
	var mi := _mesh_node(st, "Railings", _iron)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_collider(faces, "RailCollision")


## A square bar from a to b (thickness t).
static func _bar(st: SurfaceTool, a: Vector3, b: Vector3, t: float) -> void:
	var d := (b - a)
	if d.length() < 0.001:
		return
	d = d.normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * t * 0.5
	var up := side.cross(d).normalized() * t * 0.5
	var c := [side + up, -side + up, -side - up, side - up]
	for i in 4:
		var p0: Vector3 = c[i]
		var p1: Vector3 = c[(i + 1) % 4]
		_quad(st, a + p0, b + p0, b + p1, a + p1)


# ------------------------------------------------------------------ light

## Shafts of light through the largest gaps in the dome's glass. Each runs
## from its gap away from the sun until it meets something (a physics ray,
## redone every second as the sun moves), and fades out at night or when
## its gap faces away from the sun. Dust drifts in each.
func _build_shafts() -> void:
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = load("res://world/light_shaft.gdshader")
	var gaps: Array = _L.get("gaps", [])
	var dust_mesh := QuadMesh.new()
	dust_mesh.size = Vector2(0.045, 0.045)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_mat.albedo_color = Color(1.0, 0.9, 0.7, 0.85)
	dust_mesh.material = dust_mat
	_dust_mat = dust_mat
	for i in mini(shaft_count, gaps.size()):
		var g: Dictionary = gaps[i]
		var p := Vector3(g["p"][0], g["p"][1], g["p"][2])
		var nrm := Vector3(g["n"][0], g["n"][1], g["n"][2])
		var size: float = g["size"]
		var mi := MeshInstance3D.new()
		mi.name = "Shaft%d" % i
		var cyl := CylinderMesh.new()
		cyl.top_radius = size * shaft_width * 0.5
		cyl.bottom_radius = size * shaft_width * 0.5
		cyl.height = 1.0
		cyl.radial_segments = 14
		cyl.cap_top = false
		cyl.cap_bottom = false
		mi.mesh = cyl
		mi.material_override = _shaft_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 260.0
		_interior.add_child(mi)
		var dust := CPUParticles3D.new()
		dust.name = "Dust%d" % i
		dust.mesh = dust_mesh
		dust.amount = 90
		dust.lifetime = 9.0
		dust.preprocess = 9.0
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.direction = Vector3(0, 1, 0)
		dust.spread = 180.0
		dust.gravity = Vector3(0, -0.015, 0)
		dust.initial_velocity_min = 0.02
		dust.initial_velocity_max = 0.08
		dust.visibility_range_end = 120.0
		_interior.add_child(dust)
		_shafts.append([mi, dust, p, nrm, size])
	_update_shafts.call_deferred(1.0)


## Sunlight bouncing round inside off the pale stone and the leaves: a warm
## glow in the stone itself (greenhouse_stone.gdshader `fill`), fading with
## the daylight like the shafts. (Not lights: the Compatibility renderer
## draws everything a light touches again for each light, and in here that's
## millions of triangles.)
@export_range(0.0, 1.0) var glow_strength := 0.22
const GLOW_COLOUR := Color(1.0, 0.86, 0.62)


func _sun_dir() -> Vector3:
	# Towards the sun (world/day_night.gd's path), in the interior's frame.
	if _clock == null:
		_clock = get_tree().get_first_node_in_group("day_night")
	var hour: float = _clock.get("hour") if _clock else 10.0
	var w: Vector3 = preload("res://world/day_night.gd").sun_towards(hour)
	return (_interior.global_basis.inverse() * w).normalized()


func _update_shafts(delta := 1.0) -> void:
	if _shafts.is_empty() or not is_inside_tree():
		return
	var sun := _sun_dir()
	var day := smoothstep(0.05, 0.3, sun.y)
	var sky := smoothstep(-0.12, 0.2, sun.y)
	# After sunset the moon (fixed in the sky) shines in instead: fainter,
	# blue, through whichever gaps face it.
	var moonlit := 1.0 - smoothstep(-0.15, 0.02, sun.y)
	if day <= 0.0 and moonlit > 0.0:
		sun = (_interior.global_basis.inverse() * MOON_TOWARDS).normalized()
	var beam := maxf(day, moonlit)
	var col := Color(1.0, 0.9, 0.7).lerp(MOON_COLOUR, moonlit)
	_shaft_mat.set_shader_parameter("strength", shaft_strength * lerpf(1.0, 0.55, moonlit) * beam)
	_shaft_mat.set_shader_parameter("color", Vector3(col.r, col.g, col.b))
	if _dust_mat:
		_dust_mat.albedo_color = Color(col.r, col.g, col.b, lerpf(0.85, 0.45, moonlit))
	# Pollen glints in the daylight; at night only a little, in the moonlight.
	if _pollen_mat:
		var pc := Color(0.7, 0.8, 1.0).lerp(Color(1.0, 0.93, 0.72), sky)
		_pollen_mat.albedo_color = Color(pc.r, pc.g, pc.b, lerpf(0.18, 0.6, sky))
	# The undergrowth's leaves glow green with light through them by day,
	# not under the moon.
	if _shrub_mat:
		_shrub_mat.albedo_color = SHRUB_NIGHT.lerp(SHRUB_DAY, sky)
		_shrub_mat.backlight = Color(0.45, 0.6, 0.2) * sky
	var glow := GLOW_COLOUR * (glow_strength * day)
	_model_mat.set_shader_parameter("fill", Vector3(glow.r, glow.g, glow.b))
	_stone.set_shader_parameter("fill", Vector3(glow.r, glow.g, glow.b))
	var tower_room := get_node_or_null("TowerRoom")
	if tower_room and tower_room.get("shell_material"):
		(tower_room.get("shell_material") as ShaderMaterial).set_shader_parameter("fill", Vector3(glow.r, glow.g, glow.b))
	var space := get_world_3d().direct_space_state
	var to_world := _interior.global_transform
	var sc: float = _L["scale"]
	for s in _shafts:
		var mi: MeshInstance3D = s[0]
		var dust: CPUParticles3D = s[1]
		var p: Vector3 = s[2]
		var nrm: Vector3 = s[3]
		var size: float = s[4]
		var facing := clampf((nrm.dot(sun) - 0.05) / 0.3, 0.0, 1.0)
		var on := beam * facing > 0.02
		mi.visible = on
		dust.emitting = on
		dust.visible = on
		if not on:
			continue
		# From the gap down along the sunlight until it lands.
		var down := -sun
		var start := p - nrm * 0.6
		var length := 42.0
		var q := PhysicsRayQueryParameters3D.create(to_world * start, to_world * (start + down * length))
		var hit := space.intersect_ray(q)
		if hit:
			length = maxf(2.0, (to_world.affine_inverse() * (hit["position"] as Vector3)).distance_to(start))
		# Eased, so a shaft lengthens or shortens smoothly when what it
		# lands on changes.
		if s.size() > 5:
			length = lerpf(float(s[5]), length, clampf(delta * 2.0, 0.0, 1.0))
			s[5] = length
		else:
			s.append(length)
		var mid := start + down * length * 0.5
		var y := down
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y).normalized()
		mi.transform = Transform3D(Basis(x, y * length, z), mid)
		mi.set_instance_shader_parameter("fade", facing)
		dust.transform = Transform3D(Basis(x, y, z), mid)
		var rad := size * shaft_width * 0.45
		dust.emission_box_extents = Vector3(rad, length * 0.45, rad)


func _process(delta: float) -> void:
	# Every frame while you're near, so the shafts glide with the sun
	# (re-aimed once a second they visibly ticked round); now and then from
	# far off, where you can't see them.
	_t += delta
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(global_position) < 150.0
	if near or _t > 1.0:
		_t = 0.0
		_update_shafts(delta if near else 1.0)


# ------------------------------------------------------------------ butterflies

func _build_butterflies() -> void:
	var mesh: Mesh = load("res://world/models/butterfly.res")
	if mesh == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4555
	var R: float = float(_L["hole"]["radius"]) - 3.0
	var floor_y: float = _L["floor_y"]
	for k in butterfly_count:
		var fly := Node3D.new()
		fly.set_script(load("res://world/butterfly.gd"))
		fly.add_to_group("night_glow", true)
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * R
		fly.name = "Butterfly%d" % k
		fly.set("wander", 3.5)
		fly.position = _polar(r, a, floor_y + rng.randf_range(0.8, 4.0))
		_interior.add_child(fly)
		var body := MeshInstance3D.new()
		body.mesh = mesh
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.2), Vector3.ZERO)
		body.visibility_range_end = 90.0
		fly.add_child(body)


# ------------------------------------------------------------- overgrowth

## The columns round the battery, each wrapped in ivy from the floor nearly
## to the ceiling (one copy of the ivy column each, turned differently).
func _build_ivy_columns() -> void:
	var mesh := load(IVY_COLUMN) as Mesh
	if mesh == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://world/models/greenhouse/ivy_column_albedo.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://world/models/greenhouse/ivy_column_normal.jpg")
	mat.roughness = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var box := mesh.get_aabb()
	var radius := maxf(box.size.x, box.size.z) * 0.5
	var sc := (COLUMN_RADIUS + 0.2) / radius
	var floor_y: float = _L.get("floor_y", 2.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = COLUMNS.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	for i in COLUMNS.size():
		var c: Vector2 = COLUMNS[i]
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
		mm.set_instance_transform(i, Transform3D(b, Vector3(c.x, floor_y - box.position.y * sc - 0.1, c.y)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "IvyColumns"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # small, and cheap without
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = 140.0
	_interior.add_child(mmi)


## Pollen and dust drifting everywhere inside, catching the light.
func _build_pollen() -> void:
	if pollen <= 0:
		return
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.93, 0.72, 0.6)
	q.material = m
	_pollen_mat = m
	var p := CPUParticles3D.new()
	p.name = "Pollen"
	p.mesh = q
	p.amount = pollen
	p.lifetime = 24.0
	p.preprocess = 24.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(19.0, 13.0, 19.0)
	p.position = Vector3(0, float(_L.get("floor_y", 2.0)) + 13.5, 0)
	p.direction = Vector3(1, 0.3, 0)
	p.spread = 180.0
	p.gravity = Vector3(0, -0.004, 0)
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.1
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	p.local_coords = true
	p.visibility_range_end = 90.0
	_interior.add_child(p)


## Shrubs crowding the ground floor between the columns and the walls (the
## forest's own shrubs), in drifts with clearings, off the stairs;
## nothing taller than about knee height.
func _build_undergrowth() -> void:
	if undergrowth <= 0:
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var body := get_node_or_null("Body") as CollisionObject3D
	var meshes := {}
	for k in ["small", "medium", "large"]:
		var sc: Node = (load("res://world/shrubs/shrub_%s.glb" % k) as PackedScene).instantiate()
		meshes[k] = (sc.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		sc.free()
	var lists := {"small": [], "medium": [], "large": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.12
	var stair: Dictionary = _L.get("stair", {})
	var floor_y: float = _L.get("floor_y", 2.0)
	var placed := 0
	var tries := 0
	while placed < undergrowth and tries < undergrowth * 12:
		tries += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(9.0 * 9.0, 20.8 * 20.8))
		var at := Vector2(cos(a), sin(a)) * r
		# Not on the stairs' foot, and in drifts with clearings between.
		if not stair.is_empty() and r > 18.6 and _in_notch(a, float(stair["start"]) - 0.1, float(stair["end"])):
			continue
		if noise.get_noise_2d(at.x, at.y) < -0.15:
			continue
		# On the floor (straight down onto whatever's there, inside).
		var top := _interior.to_global(Vector3(at.x, floor_y + 6.0, at.y))
		var q := PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 8.0, 0))
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (body and hit["collider"] != body) or (hit["normal"] as Vector3).y < 0.7:
			continue
		var t := rng.randf()
		var kind := "small" if t < 0.15 else ("medium" if t < 0.6 else "large")
		var h: float = (meshes[kind] as Mesh).get_aabb().size.y
		var sc := lerpf(undergrowth_height.x, undergrowth_height.y, rng.randf()) / h
		var pos := _interior.to_local(hit["position"]) - Vector3(0, 0.1, 0)
		# Low and spreading: wider than they are tall.
		var wide := sc * rng.randf_range(1.5, 2.1)
		lists[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(wide, sc, wide)), pos))
		placed += 1
	# The forest's shrub material, greener and brighter (lush in the warm,
	# damp shelter).
	var mat := (load("res://world/shrubs/shrub_material.tres") as StandardMaterial3D).duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.78, 1.0, 0.72)
	mat.backlight = Color(0.45, 0.6, 0.2)
	_shrub_mat = mat
	for k in lists:
		var list: Array = lists[k]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Undergrowth_%s" % k
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # small, and cheap without
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.visibility_range_end = 90.0
		_interior.add_child(mmi)


func _build_stumps() -> void:
	var mesh := load(STUMP) as Mesh
	if stumps <= 0 or mesh == null:
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://world/models/greenhouse/mossy_stump_albedo.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://world/models/greenhouse/mossy_stump_normal.jpg")
	mat.roughness = 0.95
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var space := get_world_3d().direct_space_state
	var body := get_node_or_null("Body") as CollisionObject3D
	var box := mesh.get_aabb()
	var stair: Dictionary = _L.get("stair", {})
	var floor_y: float = _L.get("floor_y", 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2718
	var list: Array[Transform3D] = []
	var tries := 0
	while list.size() < stumps and tries < stumps * 20:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(10.0, 18.5)
		if not stair.is_empty() and r > 17.0 and _in_notch(a, float(stair["start"]) - 0.15, float(stair["end"]) + 0.05):
			continue
		var at := Vector2(cos(a), sin(a)) * r
		var clear := true
		for t in list:
			if Vector2(t.origin.x, t.origin.z).distance_to(at) < 5.0:
				clear = false
		for c in COLUMNS:
			if (c as Vector2).distance_to(at) < COLUMN_RADIUS + 2.5:
				clear = false
		if not clear:
			continue
		var top := _interior.to_global(Vector3(at.x, floor_y + 6.0, at.y))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 8.0, 0)))
		if hit.is_empty() or (body and hit["collider"] != body):
			continue
		var sc := rng.randf_range(0.7, 1.0)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
		# Sunk a little so it sits in the floor, not on it.
		var pos := _interior.to_local(hit["position"]) - basis * Vector3(box.get_center().x, box.position.y, box.get_center().z) - Vector3(0, 0.12 * sc, 0)
		list.append(Transform3D(basis, pos))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	var solid := StaticBody3D.new()
	solid.name = "StumpsBody"
	for i in list.size():
		mm.set_instance_transform(i, list[i])
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size * Vector3(0.8, 0.9, 0.85)
		cs.shape = shape
		cs.transform = list[i] * Transform3D(Basis(), box.get_center())
		solid.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Stumps"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # small, and cheap without
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = 110.0
	_interior.add_child(mmi)
	_interior.add_child(solid)


## The old tree: up through the floor (its roots spread over it), solid
## round its trunk.
func _build_old_tree() -> void:
	var mesh := load(OLD_TREE) as Mesh
	if mesh == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://world/models/greenhouse/old_tree_albedo.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://world/models/greenhouse/old_tree_normal.jpg")
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var box := mesh.get_aabb()
	var sy := tree_height / box.size.y
	var sxz := tree_width / maxf(box.size.x, box.size.z)
	var floor_y: float = _L.get("floor_y", 2.0)
	var at := Vector3(cos(tree_angle) * tree_dist, 0.0, sin(tree_angle) * tree_dist)
	# Its trunk's foot (the centre of the model's base) on the floor, a little
	# sunk so the roots come out of it.
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var basis := Basis(Vector3.UP, tree_angle + PI + tree_yaw).scaled(Vector3(sxz, sy, sxz))
	var origin := Vector3(at.x, floor_y - 0.4, at.z) - basis * foot
	var mi := MeshInstance3D.new()
	mi.name = "OldTree"
	# Its shadow barely shows under the dome, and costs a million triangles
	# (drawn once per sun shadow cascade).
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(basis, origin)
	mi.visibility_range_end = 220.0
	_interior.add_child(mi)
	# Solid trunk.
	var body := StaticBody3D.new()
	body.name = "OldTreeBody"
	var cs := CollisionShape3D.new()
	var cap := CylinderShape3D.new()
	cap.radius = 0.11 * sxz
	cap.height = 10.0
	cs.shape = cap
	cs.position = Vector3(at.x, floor_y + 5.0, at.z)
	body.add_child(cs)
	_interior.add_child(body)


## The battery tower in the middle, hollowed out (world/greenhouse_tower.gd).
func _hollow_tower() -> void:
	var site := get_parent().get_parent() if get_parent() else null
	var t := site.get_node_or_null("GreenhouseBattery") as MeshInstance3D if site else null
	if t == null:
		return
	var room := preload("res://world/greenhouse_tower.gd").new() as Node3D
	room.name = "TowerRoom"
	room.set("tower", t)
	room.set("tower_body", site.get_node_or_null("GreenhouseBatteryBody"))
	room.set("floor_y", _interior.to_global(Vector3(0, float(_L.get("floor_y", 2.0)), 0)).y)
	add_child(room)
