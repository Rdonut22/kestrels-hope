class_name HeaterPanelModel
extends Node3D

## The heater's electrical panel, built from the user's fuse box model
## (models/fuse_box.glb, Meshy "Asylum Electrical Fuse Box"), the user's
## copper coil (models/copper_coil.glb) and new parts made here.
##
## From the fuse box: the box, its meter and its power lever are kept; the
## six fuses and the knife switch are cut out; the door is cut free and
## swung shut on its hinge. The model is one welded mesh, so the cuts are
## made by triangle position (the regions below, in the model's own units,
## measured from it). Everything in this node is in those units: the parent
## scales it (heater_panel.gd).
##
## Added in their place, after the user's sketch (December 2026): a wiring
## board where the fuses were (three binding posts with nuts on the left,
## three wires crossing to three holes on the right), the coil standing
## upright between the board and the lever, a new back plate, a sharp new
## dial face for the meter (the painted one was too soft up close, and its
## needle was painted on) with a real needle, and a latch handle on the door.
##
## Orientation: the model faces +Z (the door side), +Y up, +X to the right
## seen from the front. Its back is at z -0.52.

const BOX := "res://interactables/heater/models/fuse_box.glb"
const COIL := "res://interactables/heater/models/copper_coil.glb"
const SURFACE := preload("res://materials/master_surface/master_surface.gdshader")
const DETAIL_NORMAL := preload("res://materials/master_surface/detail_normal.res")
const VARIATION := preload("res://materials/master_surface/variation_noise.res")
const BURNT := preload("res://interactables/heater/burnt_coil.gdshader")

## The front opening inside the box's rim (x0, x1, y0, y1).
const OPENING := Rect2(-0.243, -0.577, 0.921, 1.154)
## How far everything inside the rim is pushed back into the box, so the
## shut door clears the lever (the box is hollow behind its back plate).
const DEEP := 0.15
const BACK_Z := -0.29 - DEEP           # the back plate, once pushed back
## The door: its hinge (x, z) and the direction from the hinge to its free
## edge as modelled (hanging open about 122 degrees). Shut, it's widened to
## cover the whole front (the model's door is narrower than its box).
const HINGE := Vector2(-0.3206, -0.2207)
const DOOR_DIR := Vector2(-0.5255, 0.8508)
## How far the door swings open: square to the wall, no further (on the
## ship's corridor wall a rib post stands just past the hinge).
const DOOR_OPEN := deg_to_rad(88.0)
const DOOR_STRETCH := 1.27
## Cut out: the fuse block and the knife switch (x0, x1, y0, y1, z above).
const CUT_FUSES := [-0.236, 0.215, -0.565, 0.148, -0.286]
const CUT_KNIFE := [0.215, 0.515, -0.565, 0.52, -0.286]
## The lever's arm (its pivot boss and bracket stay on the box).
const LEVER_BOX := [0.515, 0.66, 0.05, 0.5, -0.236]
const LEVER_PIVOT := Vector3(0.565, -0.06, -0.165 - DEEP)
## Lever turned down (off): radians about X.
const LEVER_OFF := 2.1
## The meter's paper (behind its bezel) and the needle's pivot.
const DIAL_RECT := Rect2(-0.166, 0.267, 0.284, 0.227)
const DIAL_Z := -0.2250 - DEEP
const NEEDLE_PIVOT := Vector3(-0.018, 0.273, DIAL_Z + 0.006)
const NEEDLE_LEN := 0.135
## Needle angles (radians from straight up; + is clockwise, to the right).
const NEEDLE_MIN := -0.87
const NEEDLE_MAX := 0.87

## The wiring board (centre x, y) and its size; posts and holes on it.
const BOARD_C := Vector2(-0.03, -0.235)
const BOARD_SIZE := Vector2(0.39, 0.56)
const BOARD_T := 0.022
const POST_X := -0.145
const HOLE_X := 0.085
const ROW_Y := [-0.07, -0.235, -0.40]
## Wire i runs from post i to hole WIRE_TO[i]: all three cross.
const WIRE_TO := [2, 0, 1]
const WIRE_COLORS := [Color(0.42, 0.06, 0.04), Color(0.035, 0.035, 0.035), Color(0.62, 0.58, 0.48)]
## How far a loose nut sits up its stud (model units) and turns to tighten.
const NUT_LOOSE := 0.028
const NUT_TURNS := 3.0

## The coil, upright: centre and length (the model is 1.9 long on X).
const COIL_C := Vector3(0.30, -0.03, BACK_Z + 0.105)
const COIL_LEN := 0.84
const COIL_MODEL_LEN := 1.9

var door_pivot: Node3D
var door_mesh: MeshInstance3D
var handle: Node3D
var lever_pivot: Node3D
var needle: Node3D
var coil_old: Node3D
var coil_new: Node3D
var coil_mount: Node3D
var board: Node3D
var nuts: Array[Node3D] = []
var studs: Array[Vector3] = []
var ratchet: Node3D
## The door's free edge when shut (for the camera and the latch), model units.
var door_edge := Vector3.ZERO
var _box_mat: Material


func _ready() -> void:
	_build_box()
	_build_back_plate()
	_build_board()
	_build_coil_mount()
	coil_old = _coil(true)
	coil_old.name = "CoilBurnt"
	coil_new = _coil(false)
	coil_new.name = "CoilNew"
	coil_new.visible = false
	_build_meter()
	_build_ratchet()


# ---------------------------------------------------------------- the box ---

func _build_box() -> void:
	var scene: Node = (load(BOX) as PackedScene).instantiate()
	var mi: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var src: ArrayMesh = mi.mesh
	_box_mat = mi.get_active_material(0)
	var arr: Array = src.surface_get_arrays(0)
	scene.free()
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var body := PackedInt32Array()
	var door := PackedInt32Array()
	var lever := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var c := (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) / 3.0
		var part := _classify(c)
		if part == 0:
			body.append_array([idx[t], idx[t + 1], idx[t + 2]])
		elif part == 1:
			door.append_array([idx[t], idx[t + 1], idx[t + 2]])
		elif part == 2:
			lever.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var deep := PackedVector3Array()
	deep.resize(pos.size())
	for i in pos.size():
		deep[i] = _deepen(pos[i])

	var body_mi := MeshInstance3D.new()
	body_mi.name = "Box"
	body_mi.mesh = _sub_mesh(arr, body, func(v: Vector3, i: int) -> Vector3: return deep[i], Basis.IDENTITY, Vector3.ONE)
	add_child(body_mi)

	lever_pivot = Node3D.new()
	lever_pivot.name = "LeverPivot"
	lever_pivot.position = LEVER_PIVOT
	add_child(lever_pivot)
	var lever_mi := MeshInstance3D.new()
	lever_mi.name = "Lever"
	lever_mi.mesh = _sub_mesh(arr, lever, func(v: Vector3, i: int) -> Vector3: return deep[i] - LEVER_PIVOT, Basis.IDENTITY, Vector3.ONE)
	lever_pivot.add_child(lever_mi)

	# The door, turned shut about its hinge and widened along its length.
	var a := atan2(DOOR_DIR.y, DOOR_DIR.x)
	var shut := Basis(Vector3.UP, a)
	var h := Vector3(HINGE.x, 0.0, HINGE.y)
	var stretch := Vector3(DOOR_STRETCH, 1.0, 1.0)
	door_pivot = Node3D.new()
	door_pivot.name = "DoorPivot"
	door_pivot.position = h
	add_child(door_pivot)
	door_mesh = MeshInstance3D.new()
	door_mesh.name = "Door"
	door_mesh.mesh = _sub_mesh(arr, door, func(v: Vector3, _i: int) -> Vector3: return (shut * (v - h)) * stretch, shut, stretch)
	door_pivot.add_child(door_mesh)
	var box := door_mesh.mesh.get_aabb()
	door_edge = h + Vector3(box.end.x, 0.0, box.end.z)
	_build_handle(box)


## 0 box, 1 door, 2 lever, 3 cut away.
func _classify(c: Vector3) -> int:
	var rel := Vector2(c.x - HINGE.x, c.z - HINGE.y)
	if rel.dot(DOOR_DIR) > 0.004 and absf(rel.dot(Vector2(DOOR_DIR.y, -DOOR_DIR.x))) < 0.09 and c.x < -0.30:
		return 1
	if _in(c, CUT_FUSES) or _in(c, CUT_KNIFE):
		return 3
	if _in(c, LEVER_BOX):
		return 2
	return 0


static func _in(c: Vector3, r: Array) -> bool:
	return c.x > r[0] and c.x < r[1] and c.y > r[2] and c.y < r[3] and c.z > r[4]


## Everything inside the rim moves back DEEP; the recess's inner walls
## stretch to follow (their top, at the rim, stays put).
static func _deepen(v: Vector3) -> Vector3:
	if v.z < -0.33:
		return v
	var d := minf(minf(v.x - OPENING.position.x, OPENING.end.x - v.x), minf(v.y - OPENING.position.y, OPENING.end.y - v.y))
	if d > 0.012:
		return v - Vector3(0, 0, DEEP)
	if d > -0.022 and v.z < -0.165:
		var t := smoothstep(0.0, 1.0, clampf((-0.165 - v.z) / (0.29 - 0.165), 0.0, 1.0))
		return v - Vector3(0, 0, DEEP * t)
	return v


## A mesh from some of the source's triangles, its vertices moved by `move`
## (given the vertex and its index) and its normals and tangents turned by
## `turn` then squashed by 1 / `stretch`.
func _sub_mesh(arr: Array, tris: PackedInt32Array, move: Callable, turn: Basis, stretch: Vector3) -> ArrayMesh:
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var tan: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var remap := {}
	var p2 := PackedVector3Array()
	var n2 := PackedVector3Array()
	var t2 := PackedFloat32Array()
	var u2 := PackedVector2Array()
	var i2 := PackedInt32Array()
	var inv := Vector3(1.0 / stretch.x, 1.0 / stretch.y, 1.0 / stretch.z)
	for old in tris:
		if not remap.has(old):
			remap[old] = p2.size()
			p2.append(move.call(pos[old], old))
			n2.append(((turn * nrm[old]) * inv).normalized())
			u2.append(uv[old])
			if not tan.is_empty():
				var tv := ((turn * Vector3(tan[old * 4], tan[old * 4 + 1], tan[old * 4 + 2])) * stretch).normalized()
				t2.append_array([tv.x, tv.y, tv.z, tan[old * 4 + 3]])
		i2.append(remap[old])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = p2
	out[Mesh.ARRAY_NORMAL] = n2
	out[Mesh.ARRAY_TEX_UV] = u2
	out[Mesh.ARRAY_INDEX] = i2
	if not t2.is_empty():
		out[Mesh.ARRAY_TANGENT] = t2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	m.surface_set_material(0, _box_mat)
	return m


## A quarter-turn T latch on the door's outer face, near its free edge.
func _build_handle(door_box: AABB) -> void:
	handle = Node3D.new()
	handle.name = "Handle"
	handle.position = Vector3(door_box.end.x - 0.1, 0.02, door_box.end.z)
	door_pivot.add_child(handle)
	var steel := _surface(Color(0.32, 0.31, 0.29), 0.45, 0.9, {"wear": 0.8, "detail": 60.0, "macro": 6.0, "tint": Color(0.62, 0.42, 0.26), "tint_amount": 0.35})
	var rose := _part(handle, "Rose", _cyl(0.045, 0.045, 0.012, 24), steel, Vector3(0, 0, 0.006), Vector3(PI / 2, 0, 0))
	rose.position.z = 0.006
	_part(handle, "Stem", _cyl(0.014, 0.016, 0.04, 16), steel, Vector3(0, 0, 0.032), Vector3(PI / 2, 0, 0))
	var grip := _surface(Color(0.11, 0.1, 0.095), 0.55, 0.0, {"wear": 0.5, "detail": 80.0, "macro": 8.0})
	_part(handle, "Grip", _rounded_bar(Vector3(0.032, 0.15, 0.03), 0.012), grip, Vector3(0, 0, 0.06), Vector3.ZERO)


# --------------------------------------------------------- the new parts ---

## A new back plate behind everything inside the rim (the fuses and the
## knife switch took the old one with them), dark painted steel.
func _build_back_plate() -> void:
	var paint := _surface(Color(0.085, 0.09, 0.095), 0.62, 0.35,
		{"wear": 0.55, "detail": 30.0, "macro": 5.0, "tint": Color(0.5, 0.27, 0.12), "tint_amount": 0.55, "bright": 0.18})
	var r := OPENING.grow(0.006)
	_part(self, "BackPlate", _box(Vector3(r.size.x, r.size.y, 0.012)), paint,
		Vector3(r.get_center().x, r.get_center().y, BACK_Z - 0.0045 - 0.006), Vector3.ZERO)


## The wiring board: brown phenolic with brass binding posts (washer, stud,
## nut) on the left, brass-ringed holes on the right, three cloth-covered
## wires crossing between them.
func _build_board() -> void:
	board = Node3D.new()
	board.name = "WireBoard"
	add_child(board)
	var phenolic := _surface(Color(0.2, 0.11, 0.06), 0.38, 0.0,
		{"wear": 0.45, "detail": 50.0, "macro": 7.0, "tint": Color(0.1, 0.06, 0.04), "tint_amount": 0.5, "bright": 0.12, "cavity": 0.7})
	var front := BACK_Z + BOARD_T
	_part(board, "Board", _rounded_bar(Vector3(BOARD_SIZE.x, BOARD_SIZE.y, BOARD_T), 0.012), phenolic,
		Vector3(BOARD_C.x, BOARD_C.y, BACK_Z + BOARD_T * 0.5), Vector3.ZERO)
	# Four mounting screws in its corners.
	var screw := _surface(Color(0.5, 0.47, 0.42), 0.4, 1.0, {"wear": 0.7, "detail": 90.0, "tint": Color(0.45, 0.3, 0.2), "tint_amount": 0.4})
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_part(board, "Screw", _dome(0.011, 0.005), screw,
				Vector3(BOARD_C.x + sx * (BOARD_SIZE.x * 0.5 - 0.025), BOARD_C.y + sy * (BOARD_SIZE.y * 0.5 - 0.025), front), Vector3(PI / 2, 0, 0))
	var brass := _surface(Color(0.72, 0.55, 0.3), 0.36, 1.0,
		{"wear": 0.8, "detail": 100.0, "macro": 10.0, "tint": Color(0.3, 0.28, 0.18), "tint_amount": 0.45, "cavity": 0.8})
	var nut_mat := _surface(Color(0.62, 0.58, 0.5), 0.34, 1.0,
		{"wear": 0.9, "detail": 120.0, "macro": 12.0, "tint": Color(0.5, 0.38, 0.22), "tint_amount": 0.35, "cavity": 0.8})
	var copper := _surface(Color(0.78, 0.42, 0.25), 0.32, 1.0, {"wear": 0.6, "detail": 140.0, "tint": Color(0.25, 0.32, 0.22), "tint_amount": 0.3})
	for i in 3:
		var p := Vector3(POST_X, ROW_Y[i], front)
		studs.append(p)
		_part(board, "Washer%d" % i, _cyl(0.024, 0.024, 0.004, 28), brass, p + Vector3(0, 0, 0.002), Vector3(PI / 2, 0, 0))
		_part(board, "Stud%d" % i, _cyl(0.0085, 0.0085, 0.058, 16), brass, p + Vector3(0, 0, 0.029), Vector3(PI / 2, 0, 0))
		# The wire's bare end, looped round the stud on the washer.
		_part(board, "Loop%d" % i, _torus(0.0105, 0.0175, 24, 10), copper, p + Vector3(0, 0, 0.0065), Vector3(PI / 2, 0, 0))
		var nut := Node3D.new()
		nut.name = "Nut%d" % i
		nut.position = p + Vector3(0, 0, 0.018 + NUT_LOOSE)
		board.add_child(nut)
		_part(nut, "Hex", _cyl(0.02, 0.02, 0.016, 6), nut_mat, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		_part(nut, "Chamfer", _cyl(0.0175, 0.0195, 0.003, 6), nut_mat, Vector3(0, 0, 0.0095), Vector3(PI / 2, 0, 0))
		nuts.append(nut)
		var h := Vector3(HOLE_X, ROW_Y[i], front)
		_part(board, "Grommet%d" % i, _torus(0.0105, 0.019, 24, 10), brass, h + Vector3(0, 0, 0.003), Vector3(PI / 2, 0, 0))
		_part(board, "Hole%d" % i, _cyl(0.0105, 0.0105, 0.002, 20), _surface(Color(0.01, 0.01, 0.01), 0.9, 0.0, {}), h + Vector3(0, 0, 0.0005), Vector3(PI / 2, 0, 0))
	for i in 3:
		var a: Vector3 = studs[i] + Vector3(0.012, 0, 0.012)
		var b := Vector3(HOLE_X, ROW_Y[WIRE_TO[i]], front + 0.002)
		var lift := 0.03 + 0.022 * i
		var cloth := _surface(WIRE_COLORS[i], 0.82, 0.0, {"wear": 0.35, "detail": 160.0, "macro": 14.0, "tint": Color(0.3, 0.25, 0.18), "tint_amount": 0.35, "cavity": 0.6})
		var pts := _bezier(a, a + Vector3(0.05, 0, lift), b + Vector3(-0.04, 0, lift * 0.8), b - Vector3(0, 0, 0.01), 24)
		_part(board, "Wire%d" % i, _tube(pts, 0.0085, 12), cloth, Vector3.ZERO, Vector3.ZERO)
		# A short bare stub from the loop to where the cloth starts.
		_part(board, "Bare%d" % i, _tube(PackedVector3Array([studs[i] + Vector3(0.0, 0, 0.007), a]), 0.004, 8), copper, Vector3.ZERO, Vector3.ZERO)


## Two porcelain stand-offs with steel straps that hold the coil's ends.
func _build_coil_mount() -> void:
	coil_mount = Node3D.new()
	coil_mount.name = "CoilMount"
	add_child(coil_mount)
	var porcelain := _surface(Color(0.82, 0.79, 0.72), 0.22, 0.0, {"wear": 0.4, "detail": 90.0, "macro": 6.0, "tint": Color(0.55, 0.45, 0.32), "tint_amount": 0.45, "cavity": 0.9})
	var strap := _surface(Color(0.35, 0.34, 0.32), 0.5, 0.85, {"wear": 0.8, "detail": 90.0, "tint": Color(0.55, 0.32, 0.16), "tint_amount": 0.5})
	# The coil's end caps sit at +-0.66 of its 0.95 half length; its radius
	# is about 0.069 once scaled.
	var half := COIL_LEN * 0.5 * (0.66 / 0.95)
	var lift := COIL_C.z - BACK_Z - 0.066
	for s in [-1.0, 1.0]:
		var y: float = COIL_C.y + s * half
		_part(coil_mount, "Standoff", _rounded_bar(Vector3(0.13, 0.055, lift), 0.01), porcelain,
			Vector3(COIL_C.x, y, BACK_Z + lift * 0.5), Vector3.ZERO)
		# A half-round strap over the coil's ferrule, screwed down each side.
		var arc := PackedVector3Array()
		for k in 17:
			var t := PI * k / 16.0
			arc.append(Vector3(COIL_C.x + cos(t) * 0.074, y, COIL_C.z + sin(t) * 0.074))
		arc.insert(0, Vector3(COIL_C.x + 0.094, y, BACK_Z + lift))
		arc.append(Vector3(COIL_C.x - 0.094, y, BACK_Z + lift))
		_part(coil_mount, "Strap", _tube(arc, 0.006, 8), strap, Vector3.ZERO, Vector3.ZERO)


## The user's copper coil, upright; burnt (black, heat-blued, charred) or new.
func _coil(burnt: bool) -> Node3D:
	var holder := Node3D.new()
	holder.position = COIL_C
	add_child(holder)
	var model: Node3D = (load(COIL) as PackedScene).instantiate()
	var k := COIL_LEN / COIL_MODEL_LEN
	model.scale = Vector3.ONE * k
	# Its length (model X) stands along Y.
	model.rotation = Vector3(0, 0, PI / 2)
	holder.add_child(model)
	if burnt:
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var src := mi.get_active_material(0) as StandardMaterial3D
			var m := ShaderMaterial.new()
			m.shader = BURNT
			if src:
				m.set_shader_parameter("albedo_texture", src.albedo_texture)
				m.set_shader_parameter("normal_texture", src.normal_texture)
				m.set_shader_parameter("orm_texture", src.roughness_texture)
			mi.material_override = m
	return holder


## A crisp new dial face over the meter's painted one, and a needle.
func _build_meter() -> void:
	var dial := MeshInstance3D.new()
	dial.name = "Dial"
	var q := QuadMesh.new()
	q.size = DIAL_RECT.size
	dial.mesh = q
	dial.position = Vector3(DIAL_RECT.get_center().x, DIAL_RECT.get_center().y, DIAL_Z)
	var paper := _surface(Color(1, 1, 1), 0.78, 0.0, {"wear": 0.0, "detail": 220.0, "macro": 0.0, "cavity": 0.0})
	paper.set_shader_parameter("detail_normal_strength", 0.05)
	dial.material_override = paper
	add_child(dial)
	MeterDial.attach(self, paper, DIAL_RECT.size,
		Vector2(NEEDLE_PIVOT.x - DIAL_RECT.position.x, NEEDLE_PIVOT.y - DIAL_RECT.position.y),
		NEEDLE_LEN * 0.86, NEEDLE_MIN, NEEDLE_MAX)
	needle = Node3D.new()
	needle.name = "Needle"
	needle.position = NEEDLE_PIVOT
	add_child(needle)
	var black := _surface(Color(0.025, 0.025, 0.025), 0.4, 0.2, {})
	var tip := PackedVector3Array([Vector3(-0.0035, -0.012, 0), Vector3(0.0035, -0.012, 0), Vector3(0.0006, NEEDLE_LEN, 0), Vector3(-0.0006, NEEDLE_LEN, 0)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	for v in [tip[0], tip[2], tip[1], tip[0], tip[3], tip[2]]:
		st.add_vertex(v)
	var nm := MeshInstance3D.new()
	nm.mesh = st.commit()
	nm.material_override = black
	needle.add_child(nm)
	_part(needle, "Hub", _cyl(0.012, 0.012, 0.006, 20), black, Vector3(0, 0, 0.001), Vector3(PI / 2, 0, 0))
	set_needle(NEEDLE_MIN)


## Gana's ratchet, shown on a nut while he turns it.
func _build_ratchet() -> void:
	ratchet = Node3D.new()
	ratchet.name = "Ratchet"
	ratchet.visible = false
	add_child(ratchet)
	var chrome := _surface(Color(0.66, 0.67, 0.68), 0.22, 1.0, {"wear": 0.5, "detail": 120.0, "macro": 10.0, "tint": Color(0.5, 0.45, 0.4), "tint_amount": 0.25})
	var rubber := _surface(Color(0.09, 0.09, 0.1), 0.85, 0.0, {"detail": 150.0, "macro": 10.0})
	_part(ratchet, "Socket", _cyl(0.026, 0.026, 0.05, 24), chrome, Vector3(0, 0, 0.022), Vector3(PI / 2, 0, 0))
	_part(ratchet, "Head", _cyl(0.034, 0.034, 0.024, 28), chrome, Vector3(0, 0, 0.06), Vector3(PI / 2, 0, 0))
	_part(ratchet, "Shaft", _rounded_bar(Vector3(0.026, 0.2, 0.016), 0.007), chrome, Vector3(0, -0.115, 0.06), Vector3.ZERO)
	_part(ratchet, "Grip", _cyl(0.019, 0.017, 0.15, 20), rubber, Vector3(0, -0.28, 0.06), Vector3.ZERO)


# ------------------------------------------------------------- controls ---

## 0 shut .. 1 open as the model hung (about 122 degrees).
func set_door(t: float) -> void:
	door_pivot.rotation.y = -DOOR_OPEN * clampf(t, 0.0, 1.0)


## 0 up (on) .. 1 down (off).
func set_lever(t: float) -> void:
	lever_pivot.rotation.x = LEVER_OFF * clampf(t, 0.0, 1.0)


func set_needle(angle: float) -> void:
	needle.rotation.z = -clampf(angle, NEEDLE_MIN - 0.04, NEEDLE_MAX + 0.04)


## A nut from loose (0) to tight (1): it screws down its stud.
func set_nut(i: int, t: float) -> void:
	var p: Vector3 = studs[i] + Vector3(0, 0, 0.018 + NUT_LOOSE * (1.0 - clampf(t, 0.0, 1.0)))
	nuts[i].position = p
	nuts[i].rotation.z = -t * TAU * NUT_TURNS


## The ratchet on nut i, its handle at `angle` (radians), or hidden (-1).
func show_ratchet(i: int, angle := 0.0) -> void:
	ratchet.visible = i >= 0
	if i >= 0:
		ratchet.position = nuts[i].position + Vector3(0, 0, 0.004)
		ratchet.rotation.z = angle


## A coil's way out: 0 seated .. 1 pulled clear of its straps.
func set_coil_out(coil: Node3D, t: float) -> void:
	var e := clampf(t, 0.0, 1.0)
	coil.position = COIL_C + Vector3(0, e * 0.03, e * 0.28)
	coil.rotation = Vector3(e * 0.25, 0, e * 0.12)


# ------------------------------------------------------------- helpers ---

## A master-surface material (materials/master_surface/): colour, roughness,
## metal, and per-part detail options.
static func _surface(color: Color, rough: float, metal: float, o: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter("albedo_color", color)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("detail_normal_texture", DETAIL_NORMAL)
	m.set_shader_parameter("variation_noise", VARIATION)
	# Detail repeats per metre of the world (the parts are small).
	m.set_shader_parameter("detail_scale", float(o.get("detail", 40.0)))
	m.set_shader_parameter("detail_normal_strength", 0.18)
	m.set_shader_parameter("detail_fade_start", 1.5)
	m.set_shader_parameter("detail_fade_end", 6.0)
	m.set_shader_parameter("macro_enabled", float(o.get("macro", 4.0)) > 0.0)
	m.set_shader_parameter("macro_scale", float(o.get("macro", 4.0)))
	m.set_shader_parameter("macro_brightness", float(o.get("bright", 0.1)))
	m.set_shader_parameter("macro_tint", o.get("tint", Color(1.0, 0.93, 0.82)))
	m.set_shader_parameter("macro_tint_amount", float(o.get("tint_amount", 0.25)))
	m.set_shader_parameter("wear_source", 1 if float(o.get("wear", 0.0)) > 0.0 else 0)
	m.set_shader_parameter("wear_edge_strength", float(o.get("wear", 0.5)))
	m.set_shader_parameter("wear_curvature_radius", 0.01)
	m.set_shader_parameter("cavity_strength", float(o.get("cavity", 0.6)))
	return m


static func _part(parent: Node, name_: String, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _cyl(top: float, bottom: float, h: float, segs: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func _torus(inner: float, outer: float, rings: int, segs: int) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = segs
	return t


static func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


## A screw head: a low dome.
static func _dome(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h * 2.0
	s.is_hemisphere = true
	s.radial_segments = 16
	s.rings = 4
	return s


## A box with rounded edges (corner radius r), for the board, stand-offs,
## grips: lofted round-cornered rectangle with rounded front and back rims.
static func _rounded_bar(s: Vector3, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := s.x * 0.5 - r
	var hy := s.y * 0.5 - r
	var hz := s.z * 0.5
	var ring := PackedVector2Array()   # the outline, round-cornered
	var rn := PackedVector2Array()
	var corners := [Vector2(hx, hy), Vector2(-hx, hy), Vector2(-hx, -hy), Vector2(hx, -hy)]
	for c in 4:
		for k in 5:
			var a := (c + k / 4.0) * PI / 2.0
			var d := Vector2(cos(a), sin(a))
			ring.append(corners[c] + d * r)
			rn.append(d)
	# Rim profile: from the back face round to the front face, an edge radius
	# of min(r, hz).
	var e := minf(r, hz) * 0.9
	var prof := []   # [inset, z, normal xy weight, normal z]
	for k in 4:
		var a := -PI / 2 + k * (PI / 2) / 3.0
		prof.append([e - cos(a) * e, -hz + e + sin(a) * e, cos(a), sin(a)])
	for k in 4:
		var a := k * (PI / 2) / 3.0
		prof.append([e - cos(a) * e, hz - e + sin(a) * e, cos(a), sin(a)])
	var n := ring.size()
	for j in prof.size() - 1:
		for i in n:
			var i2 := (i + 1) % n
			var v := []
			var nn := []
			for pair in [[i, j], [i2, j], [i2, j + 1], [i, j + 1]]:
				var pr: Array = prof[pair[1]]
				var o: Vector2 = ring[pair[0]] - rn[pair[0]] * float(pr[0])
				v.append(Vector3(o.x, o.y, pr[1]))
				nn.append(Vector3(rn[pair[0]].x * pr[2], rn[pair[0]].y * pr[2], pr[3]).normalized())
			for t in [0, 2, 1, 0, 3, 2]:
				st.set_normal(nn[t])
				st.set_uv(Vector2(v[t].x + v[t].z, v[t].y))
				st.add_vertex(v[t])
	# Caps (front and back), fanned from the centre.
	for side in [-1.0, 1.0]:
		var pr: Array = prof[0] if side < 0 else prof[prof.size() - 1]
		for i in n:
			var i2 := (i + 1) % n
			var a: Vector2 = ring[i] - rn[i] * float(pr[0])
			var b: Vector2 = ring[i2] - rn[i2] * float(pr[0])
			var tri := [Vector3(0, 0, pr[1]), Vector3(a.x, a.y, pr[1]), Vector3(b.x, b.y, pr[1])]
			var order := [0, 2, 1] if side > 0 else [0, 1, 2]
			for t in order:
				st.set_normal(Vector3(0, 0, side))
				st.set_uv(Vector2(tri[t].x, tri[t].y))
				st.add_vertex(tri[t])
	st.generate_tangents()
	return st.commit()


static func _bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		var u := 1.0 - t
		out.append(a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t)
	return out


## A round tube along a polyline (parallel-transported frames), capped.
static func _tube(pts: PackedVector3Array, r: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tang := PackedVector3Array()
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		tang.append(t)
	var up := Vector3.UP if absf(tang[0].dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var nrm := tang[0].cross(up).normalized()
	var frames := []
	var length := 0.0
	var lens := PackedFloat32Array()
	for i in pts.size():
		if i > 0:
			var axis := tang[i - 1].cross(tang[i])
			if axis.length() > 1e-6:
				nrm = nrm.rotated(axis.normalized(), tang[i - 1].angle_to(tang[i]))
			length += pts[i].distance_to(pts[i - 1])
		lens.append(length)
		frames.append([nrm, tang[i].cross(nrm).normalized()])
	for i in pts.size() - 1:
		for k in segs:
			var corners := []
			for pair in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var a: float = TAU * pair[1] / segs
				var f: Array = frames[pair[0]]
				var d: Vector3 = (f[0] as Vector3) * cos(a) + (f[1] as Vector3) * sin(a)
				corners.append([pts[pair[0]] + d * r, d, Vector2(float(pair[1]) / segs, lens[pair[0]] / (TAU * r))])
			for t in [0, 2, 1, 0, 3, 2]:
				st.set_normal(corners[t][1])
				st.set_uv(corners[t][2])
				st.add_vertex(corners[t][0])
	for end in [0, pts.size() - 1]:
		var f: Array = frames[end]
		var n: Vector3 = -tang[end] if end == 0 else tang[end]
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			var p0: Vector3 = pts[end] + ((f[0] as Vector3) * cos(a0) + (f[1] as Vector3) * sin(a0)) * r
			var p1: Vector3 = pts[end] + ((f[0] as Vector3) * cos(a1) + (f[1] as Vector3) * sin(a1)) * r
			var tri := [pts[end], p1, p0] if end != 0 else [pts[end], p0, p1]
			for v in tri:
				st.set_normal(n)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(v)
	st.generate_tangents()
	return st.commit()
