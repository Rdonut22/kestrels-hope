@tool
class_name RoutingBoard
extends Node3D

## The Kestrel's auxiliary power routing board: an electromechanical
## switchboard. Each of its sections is a length of real cable clamped to a
## toothed gear; turning the gear swings the cable's brass shoes from one set
## of fixed terminals to the next, so power passes only where the metal
## meets. ui/reroute_puzzle.gd is the puzzle played on it; this is the
## machine.
##
## How a section works, back to front:
##   gear      44 teeth, brass, cut as true involutes
##   pinion    11 teeth, steel, at the gear's lower right: a 4:1 drive, so one
##             whole turn of the pinion swings the cable a quarter turn
##   cam       steel, four notches; a sprung roller (upper left) drops into
##             one at each quarter turn and holds the section there
##   disc      phenolic, carrying the cable in screwed clamps
##   cable     insulated, its copper strands bared and crimped into shoes
##   terminals brass bars on porcelain, fixed between neighbouring sections
##   lamp      a small neon (lower left), lit while the section is live
##
## Coordinates (metres): the board stands in the XY plane facing +Z, +Y up,
## +X to the right seen from the front, origin at the middle of the grid.
## A section's `turn` counts quarter turns clockwise seen from the front.
## Built at runtime in _ready(): a saved scene holds only this node.

const N := 1
const E := 2
const S := 4
const W := 8

const COLS := 6
const ROWS := 4
const CELL := 0.12

## The drive: tooth counts, module (pitch diameter / teeth), and where the
## pinion sits from the gear's centre.
const GEAR_TEETH := 44
const PINION_TEETH := 11
const MODULE := 0.0460 * 2.0 / GEAR_TEETH
const PINION_DIR := -PI / 4
const PINION_DIST := (GEAR_TEETH + PINION_TEETH) * MODULE * 0.5
const PRESSURE := deg_to_rad(20.0)
## The detent: the cam's radius, its notches, and the roller riding on it.
const CAM_R := 0.034
const NOTCH_DEPTH := 0.0034
const NOTCH_HALF := 0.15
const ROLLER_R := 0.0035
const DETENT_DIR := PI * 0.75
const DETENT_BLOCK := 0.058
## The cable: its height off the board, radius, and where its shoes and the
## fixed terminals meet (from the section's centre).
const WIRE_Z := 0.030
const WIRE_R := 0.0058
const SHOE_END := 0.0508
const TERMINAL_START := 0.0512
const LAMP_AT := Vector2(-0.047, -0.047)

const CABLES := [Color(0.40, 0.055, 0.035), Color(0.035, 0.034, 0.033), Color(0.60, 0.53, 0.40), Color(0.42, 0.24, 0.06)]
const AGED := preload("res://interactables/routing/aged_part.gdshader")
const LETTERING := preload("res://ui/fonts/barlow-condensed-latin-600-normal.woff2")

## A layout to show when the scene is opened on its own (bit masks, row by
## row; -1: no section).
@export var preview_in_editor := false:
	set(v):
		preview_in_editor = v
		if is_inside_tree() and Engine.is_editor_hint():
			_clear()
			if v:
				build([[E | W, S | E, W | E], [N | S, N | E | W, S | W]], 0, [])

## How far gone it is (1: as designed; 0: clean). Set before build().
@export_range(0.0, 1.5) var rust := 1.0
@export_range(0.0, 1.5) var grime := 1.0

var key: Node3D
var _mats := {}
var _gears := {}      # Vector2i -> Node3D, turned
var _pinions := {}
var _plungers := {}
var _springs := {}
var _lamps := {}
var _outputs: Array[MeshInstance3D] = []
var _output_lights: Array[OmniLight3D] = []
var _grid := Vector2i(COLS, ROWS)


## Triangles by material, committed as one mesh with a named surface each.
class Kit:
	var parts := {}

	func on(mat: String) -> Hardware.Mesher:
		if not parts.has(mat):
			parts[mat] = Hardware.Mesher.new()
		return parts[mat]

	func commit(mats: Dictionary) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for name: String in parts:
			(parts[name] as Hardware.Mesher).commit(mats[name], mesh)
			mesh.surface_set_name(mesh.get_surface_count() - 1, name)
		return mesh


func _ready() -> void:
	if Engine.is_editor_hint() and preview_in_editor:
		preview_in_editor = true


func _clear() -> void:
	for c in get_children():
		c.free()
	for d: Dictionary in [_gears, _pinions, _plungers, _springs, _lamps]:
		d.clear()
	_outputs.clear()
	_output_lights.clear()


# ------------------------------------------------------------ the board ---

## Builds the board for `layout` (rows of bit masks; -1 is a dead cell),
## fed from the left at `source_row`; `outputs` is [[row, label]...] on the
## right.
func build(layout: Array, source_row: int, outputs: Array) -> void:
	_make_materials()
	_grid = Vector2i((layout[0] as Array).size(), layout.size())
	var dead := _dead_rect(layout)
	if dead.size.x >= 0.0:
		# The fire: it broke out at the split in cell A's lid.
		for m: Material in _mats.values():
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("fire", Vector3(dead.get_center().x + 0.075, dead.get_center().y, 0.165))
	var rotors := {}
	for type: int in [E | W, N | E, N | E | W]:
		rotors[type] = _rotor_mesh(type)
	var pinion := _pinion_mesh()
	var plunger := _plunger_mesh()
	var spring := _spring_mesh()
	var fixed := Kit.new()   # everything that never moves, in one mesh
	var lens := _lens_mesh(0.0046)
	for r in _grid.y:
		for c in _grid.x:
			var mask: int = layout[r][c]
			if mask <= 0:
				continue
			var p := Vector2i(c, r)
			var at := cell_centre(p)
			var gear := _mesh_node("Section%d_%d" % [c, r], rotors[type_of(mask)], at)
			gear.set_surface_override_material((gear.mesh as ArrayMesh).surface_find_by_name("Cable"), _mats["Cable%d" % ((c * 3 + r * 5) % CABLES.size())])
			_gears[p] = gear
			var dir := Vector3(cos(PINION_DIR), sin(PINION_DIR), 0)
			_pinions[p] = _mesh_node("Pinion%d_%d" % [c, r], pinion, at + dir * PINION_DIST)
			var out := Basis(Vector3.BACK, DETENT_DIR)
			_plungers[p] = _mesh_node("Plunger%d_%d" % [c, r], plunger, at)
			(_plungers[p] as Node3D).basis = out
			_springs[p] = _mesh_node("Spring%d_%d" % [c, r], spring, at)
			(_springs[p] as Node3D).basis = out
			_lamps[p] = _mesh_node("Lamp%d_%d" % [c, r], lens, at + Vector3(LAMP_AT.x, LAMP_AT.y, 0.0075))
			_section_fittings(fixed, at)
			set_turn(p, 0.0)
	_terminals(fixed, layout, source_row, outputs)
	_panel(fixed)
	_cell_b(fixed, source_row)
	_cell_a(fixed, layout)
	for i in outputs.size():
		_output(fixed, i, outputs[i][0], outputs[i][1])
	var body := _mesh_node("Fixed", fixed.commit(_mats), Vector3.ZERO)
	body.name = "Fixed"
	key = _build_key()


## The middle of a section, on the board's face.
func cell_centre(p: Vector2i) -> Vector3:
	return Vector3((p.x - (_grid.x - 1) * 0.5) * CELL, ((_grid.y - 1) * 0.5 - p.y) * CELL, 0.0)


func has_section(p: Vector2i) -> bool:
	return _gears.has(p)


## The section under a point on the board (its own XY), or (-1, -1).
func section_at(at: Vector2) -> Vector2i:
	var p := Vector2i(floori(at.x / CELL + _grid.x * 0.5), floori(_grid.y * 0.5 - at.y / CELL))
	return p if _gears.has(p) else Vector2i(-1, -1)


## A mask's kind of section, as it's modelled: straight (E-W), elbow (N-E)
## or tee (N-E-W).
static func type_of(mask: int) -> int:
	for type: int in [E | W, N | E, N | E | W]:
		if turns_to(type, mask) >= 0:
			return type
	return 0


## Quarter turns clockwise that bring `type` round to `mask` (-1: none do).
static func turns_to(type: int, mask: int) -> int:
	for q in 4:
		if turned(type, q) == mask:
			return q
	return -1


## A mask turned `q` quarters clockwise.
static func turned(mask: int, q: int) -> int:
	q = posmod(q, 4)
	return ((mask << q) | (mask >> (4 - q))) & 15


# ------------------------------------------------------------ the motion ---

## Where the drive has a section: quarter turns clockwise, any fraction. The
## pinion follows at 4:1 the other way and the roller rides the cam.
func set_turn(p: Vector2i, turn: float) -> void:
	var a := -turn * PI / 2
	(_gears[p] as Node3D).rotation.z = a
	(_pinions[p] as Node3D).rotation.z = pinion_angle(a)
	var r := roller_distance(turn)
	(_plungers[p] as Node3D).position = cell_centre(p) + Vector3(cos(DETENT_DIR), sin(DETENT_DIR), 0) * r
	var spring: Node3D = _springs[p]
	# The spring fills what's left between the plunger's collar and its block.
	var from := r + 0.006
	spring.position = cell_centre(p) + Vector3(cos(DETENT_DIR), sin(DETENT_DIR), 0) * from
	spring.basis = Basis(Vector3.BACK, DETENT_DIR) * Basis.from_scale(Vector3(DETENT_BLOCK - from, 1, 1))


## The pinion's angle for a gear angle: a tooth of one in a gap of the other
## where they meet.
static func pinion_angle(gear_angle: float) -> float:
	var gap := PINION_DIR   # the gear has a gap here at rest (see the test)
	var tooth := fposmod(gap + PI, TAU / PINION_TEETH)
	return tooth - gear_angle * GEAR_TEETH / PINION_TEETH


## How far the roller's axle is from the section's centre.
static func roller_distance(turn: float) -> float:
	var off := (turn - roundf(turn)) * PI / 2
	return _cam_radius(off) + ROLLER_R


## The cam's radius `off` radians from the middle of a notch.
static func _cam_radius(off: float) -> float:
	var x := clampf(absf(off) / NOTCH_HALF, 0.0, 1.0)
	return CAM_R - NOTCH_DEPTH * (0.5 + 0.5 * cos(x * PI))


func set_lamp(p: Vector2i, on: bool) -> void:
	(_lamps[p] as MeshInstance3D).set_surface_override_material(0, _mats["NeonOn" if on else "NeonOff"])


func set_output(i: int, on: bool) -> void:
	_outputs[i].set_surface_override_material(0, _mats["JewelOn" if on else "JewelOff"])
	_output_lights[i].visible = on


## Where a section's shoe meets its terminal, on side `d` (N, E, S or W).
func contact_point(p: Vector2i, d: int) -> Vector3:
	return cell_centre(p) + _side(d) * SHOE_END + Vector3(0, 0, WIRE_Z)


static func _side(d: int) -> Vector3:
	match d:
		N: return Vector3.UP
		E: return Vector3.RIGHT
		S: return Vector3.DOWN
	return Vector3.LEFT


## The top of a section's pinion shaft, where the key fits.
func key_seat(p: Vector2i) -> Vector3:
	return cell_centre(p) + Vector3(cos(PINION_DIR), sin(PINION_DIR), 0) * PINION_DIST


# --------------------------------------------------------- moving parts ---

func _rotor_mesh(type: int) -> ArrayMesh:
	var k := Kit.new()
	# The gear: a toothed rim round a thinner web.
	_plate(k.on("Brass"), gear_outline(GEAR_TEETH, MODULE), 0.006, 0.014, 0.0400, 0.0005)
	Hardware.lathe(k.on("Brass"), [Vector2(0.026, 0.0108), Vector2(0.0401, 0.0108), Vector2(0.0401, 0.0108), Vector2(0.0401, 0.014)], 88)
	# The cam that the roller drops into.
	var cam := PackedVector2Array()
	for i in 160:
		var a := TAU * i / 160
		var off := wrapf(a - PI / 4, -PI / 4, PI / 4)
		cam.append(Vector2(cos(a), sin(a)) * _cam_radius(off))
	_plate(k.on("Steel"), cam, 0.0112, 0.018, 0.020, 0.0004)
	# The phenolic disc and its four screws.
	Hardware.lathe(k.on("Phenolic"), [Vector2(0, 0.022), Vector2(0.0272, 0.022), Vector2(0.0272, 0.022), Vector2(0.0285, 0.0207),
		Vector2(0.0285, 0.0207), Vector2(0.0285, 0.0178)], 64)
	for i in 4:
		var a := PI / 4 + i * PI / 2
		_screw(k, Vector3(cos(a) * 0.0235, sin(a) * 0.0235, 0.022), 0.0025, a * 1.7 + i)
	var arms: Array[int] = []
	for d: int in [N, E, S, W]:
		if type & d:
			arms.append(d)
	var cable := k.on("Cable")
	if type == (N | E):
		var a := Vector3(0, 0.036, WIRE_Z)
		var b := Vector3(0.036, 0, WIRE_Z)
		_tube(cable, HeaterPanelModel._bezier(a, Vector3(0, 0.009, WIRE_Z), Vector3(0.009, 0, WIRE_Z), b, 22), WIRE_R, 14)
	else:
		# Never quite straight: it was bent to fit by hand.
		_tube(cable, HeaterPanelModel._bezier(Vector3(-0.036, 0, WIRE_Z), Vector3(-0.010, 0.0022, WIRE_Z + 0.0006),
			Vector3(0.012, -0.0020, WIRE_Z), Vector3(0.036, 0, WIRE_Z), 20), WIRE_R, 14)
	if type == (N | E | W):
		_tube(cable, PackedVector3Array([Vector3(0, 0.006, WIRE_Z), Vector3(0.0008, 0.02, WIRE_Z), Vector3(0, 0.036, WIRE_Z)]), WIRE_R, 14)
		# The branch is joined in a brass splice block, two screws down on it.
		_box(k.on("Brass"), Vector3(0, 0.001, WIRE_Z), Vector3(0.019, 0.0165, 0.0155), 0.0012)
		for x in [-0.005, 0.005]:
			_screw(k, Vector3(x, 0.0, WIRE_Z + 0.0077), 0.0024, x * 400.0)
	for d in arms:
		_arm_end(k, Basis(Vector3.BACK, _side(d).signed_angle_to(Vector3.RIGHT, Vector3.FORWARD)))
	return k.commit(_mats)


## What finishes a cable off, along +X of `turn`: a clamp on the disc, a
## rubber sleeve, the bared strands, the crimped lug and its contact shoe.
func _arm_end(k: Kit, turn: Basis) -> void:
	var xf := Transform3D(turn, Vector3.ZERO)
	_clamp(k, xf * Transform3D(Basis(), Vector3(0.0185, 0, 0)))
	_tube(k.on("Rubber"), _line(xf, 0.0305, 0.0365), WIRE_R + 0.0007, 14)
	# Seven strands, twisted.
	_tube(k.on("Copper"), _line(xf, 0.036, 0.0432), 0.0015, 6)
	for s in 6:
		var pts := PackedVector3Array()
		for i in 7:
			var t := i / 6.0
			var a := TAU * s / 6 + t * 1.5
			pts.append(xf * Vector3(lerpf(0.036, 0.0432, t), cos(a) * 0.0030, WIRE_Z + sin(a) * 0.0030))
		_tube(k.on("Copper"), pts, 0.00155, 6)
	_tube(k.on("Brass"), _line(xf, 0.0418, 0.0462), 0.0051, 14)
	_box(k.on("Brass"), Vector3(0.0474, 0, WIRE_Z), Vector3(0.0040, 0.0078, 0.0086), 0.0006, xf)
	# The face that wears: a copper pad, wider than the lug.
	_box(k.on("Copper"), Vector3(0.0500, 0, WIRE_Z), Vector3(0.0016, 0.0092, 0.0098), 0.0004, xf)


static func _line(xf: Transform3D, x0: float, x1: float) -> PackedVector3Array:
	return PackedVector3Array([xf * Vector3(x0, 0, WIRE_Z), xf * Vector3(x1, 0, WIRE_Z)])


## A bent steel strap over the cable, screwed down either side of it.
func _clamp(k: Kit, xf: Transform3D) -> void:
	const HALF := 0.0032
	const INNER := WIRE_R + 0.0002
	const OUTER := WIRE_R + 0.0013
	var rows := []
	var mids := PackedVector3Array()
	for i in 15:
		# From the disc up one side, over the cable and down the other.
		var t := i / 14.0
		var a := lerpf(-0.35, PI + 0.35, t)
		var d := Vector3(0, cos(a), sin(a))
		if i == 0 or i == 14:
			d = Vector3(0, d.y / absf(d.y), 0)
		var c := Vector3(0, 0, WIRE_Z)
		var lo := c + d * INNER
		var hi := c + d * OUTER
		if i == 0 or i == 14:
			lo.z = 0.022
			hi.z = 0.022
		var x := Vector3(HALF, 0, 0)
		var row := PackedVector3Array()
		for q: Vector3 in [hi - x, hi + x, hi + x, lo + x, lo + x, lo - x, lo - x, hi - x]:
			row.append(xf * q)
		rows.append(row)
		mids.append(xf * ((lo + hi) * 0.5))
	k.on("Zinc").grid(rows, true, func(c: Vector3, j: int) -> Vector3: return c - (mids[j] + mids[j + 1]) * 0.5)
	for s in [-1.0, 1.0]:
		_box(k.on("Zinc"), Vector3(0, s * 0.0100, 0.0225), Vector3(HALF * 2, 0.0070, 0.0012), 0.0003, xf)
		_screw(k, xf * Vector3(0, s * 0.0107, 0.0231), 0.0021, s + xf.basis.x.x * 2.0)


func _pinion_mesh() -> ArrayMesh:
	var k := Kit.new()
	_plate(k.on("Steel"), gear_outline(PINION_TEETH, MODULE), 0.005, 0.0155, 0.003, 0.0005)
	# Its shaft, squared at the top for the key.
	Hardware.lathe(k.on("Steel"), [Vector2(0.0048, 0.0158), Vector2(0.0048, 0.0158), Vector2(0.0048, 0.0154)], 24)
	Hardware.lathe(k.on("Steel"), [Vector2(0.0, 0.0170), Vector2(0.0042, 0.0170), Vector2(0.0042, 0.0170), Vector2(0.0048, 0.0164), Vector2(0.0048, 0.0150)], 24)
	_box(k.on("Zinc"), Vector3(0, 0, 0.0195), Vector3(0.0044, 0.0044, 0.0060), 0.0004)
	return k.commit(_mats)


## The detent's plunger, along +X from the roller's axle (its origin).
func _plunger_mesh() -> ArrayMesh:
	var k := Kit.new()
	var z := 0.0162
	Hardware.lathe(k.on("Zinc"), [Vector2(0, z + 0.0016), Vector2(ROLLER_R - 0.0004, z + 0.0016), Vector2(ROLLER_R - 0.0004, z + 0.0016),
		Vector2(ROLLER_R, z + 0.0012), Vector2(ROLLER_R, z - 0.0016)], 24)
	Hardware.lathe(k.on("Brass"), [Vector2(0, z + 0.0032), Vector2(0.0011, z + 0.0032), Vector2(0.0011, z + 0.0032), Vector2(0.0011, z)], 12)
	# A fork over the roller, then the rod and the collar the spring pushes on.
	_box(k.on("Steel"), Vector3(0.0020, 0, z + 0.0022), Vector3(0.0074, 0.0040, 0.0011), 0.0003)
	_box(k.on("Steel"), Vector3(0.0050, 0, z + 0.0006), Vector3(0.0018, 0.0048, 0.0042), 0.0003)
	_tube(k.on("Steel"), PackedVector3Array([Vector3(0.005, 0, z), Vector3(0.0225, 0, z)]), 0.0013, 10)
	return k.commit(_mats)


## The detent's spring, one unit long on +X (set_turn stretches it).
func _spring_mesh() -> ArrayMesh:
	var k := Kit.new()
	var pts := PackedVector3Array()
	const COILS := 6
	for i in COILS * 12 + 1:
		var a := TAU * i / 12.0
		pts.append(Vector3(float(i) / (COILS * 12), cos(a) * 0.0027, 0.0162 + sin(a) * 0.0027))
	# Drawn as a ribbon of round wire: rings set across the coil's own turn.
	var rows := []
	for i in pts.size():
		var a := TAU * i / 12.0
		var radial := Vector3(0, cos(a), sin(a))
		var row := PackedVector3Array()
		for j in 6:
			var b := TAU * j / 6
			# (0.014: the length it's usually squeezed to, so the wire stays round.)
			row.append(pts[i] + radial * cos(b) * 0.0006 + Vector3(sin(b) * 0.0006 / 0.014, 0, 0))
		rows.append(row)
	k.on("Zinc").grid(rows, true, func(c: Vector3, j: int) -> Vector3:
		var d := c - (pts[j] + pts[j + 1]) * 0.5
		return Vector3(d.x * 0.0002, d.y, d.z))
	return k.commit(_mats)


## The T-handled key that turns whichever pinion it's fitted to.
func _build_key() -> Node3D:
	var k := Kit.new()
	Hardware.lathe(k.on("Oxide"), [Vector2(0.0, 0.074), Vector2(0.0040, 0.074), Vector2(0.0052, 0.0728), Vector2(0.0052, 0.060), Vector2(0.0052, 0.060),
		Vector2(0.0036, 0.058), Vector2(0.0036, 0.032), Vector2(0.0036, 0.032), Vector2(0.0054, 0.029), Vector2(0.0054, 0.0172)], 24)
	Hardware.loft(k.on("Oxide"), [Vector3(-0.0232, 0, 0.067), Vector3(-0.0225, 0, 0.067), Vector3(-0.018, 0, 0.067), Vector3(0, 0, 0.067),
		Vector3(0.018, 0, 0.067), Vector3(0.0225, 0, 0.067), Vector3(0.0232, 0, 0.067)],
		[Vector2(0.0008, 0.0008), Vector2(0.0036, 0.0036), Vector2(0.0040, 0.0040), Vector2(0.0033, 0.0033), Vector2(0.0040, 0.0040),
		Vector2(0.0036, 0.0036), Vector2(0.0008, 0.0008)], Vector3.UP, Vector3.BACK, 16, 2.2)
	# A dab of worn red paint on one end: it shows the turn.
	_tube(k.on("RedPaint"), PackedVector3Array([Vector3(0.0125, 0, 0.067), Vector3(0.0195, 0, 0.067)]), 0.0043, 14)
	return _mesh_node("Key", k.commit(_mats), Vector3.ZERO)


# ---------------------------------------------------------- fixed parts ---

## What each section leaves on the board: the detent's block, the pinion's
## bushing and the lamp's bezel.
func _section_fittings(k: Kit, at: Vector3) -> void:
	var xf := Transform3D(Basis(Vector3.BACK, DETENT_DIR), at)
	_box(k.on("Steel"), Vector3(DETENT_BLOCK + 0.0055, 0, 0.0115), Vector3(0.011, 0.0125, 0.020), 0.0010, xf)
	_screw(k, xf * Vector3(DETENT_BLOCK + 0.0060, 0, 0.0215), 0.0030, at.x * 30.0 + at.y * 17.0)
	var bush := at + Vector3(cos(PINION_DIR), sin(PINION_DIR), 0) * PINION_DIST
	Hardware.lathe(k.on("Brass"), [Vector2(0.002, 0.0048), Vector2(0.0085, 0.0048), Vector2(0.0085, 0.0048), Vector2(0.0085, 0.0)], 24, Transform3D(Basis(), bush))
	var lamp := at + Vector3(LAMP_AT.x, LAMP_AT.y, 0)
	Hardware.lathe(k.on("Zinc"), [Vector2(0.0044, 0.0060), Vector2(0.0050, 0.0078), Vector2(0.0058, 0.0078), Vector2(0.0066, 0.0066), Vector2(0.0066, 0.0066),
		Vector2(0.0066, 0.003), Vector2(0.0066, 0.003), Vector2(0.0082, 0.003), Vector2(0.0082, 0.003), Vector2(0.0082, 0.0)], 24, Transform3D(Basis(), lamp))
	# The gear's thrust washer, seen between the teeth and the board.
	Hardware.lathe(k.on("DarkMetal"), [Vector2(0.0, 0.0056), Vector2(0.036, 0.0056), Vector2(0.036, 0.0056), Vector2(0.036, 0.0)], 40, Transform3D(Basis(), at))


## A brass bar on porcelain wherever two sections can meet, at the feed and
## at each output.
func _terminals(k: Kit, layout: Array, source_row: int, outputs: Array) -> void:
	for r in _grid.y:
		for c in _grid.x:
			var p := Vector2i(c, r)
			if not _gears.has(p):
				continue
			var at := cell_centre(p)
			if _gears.has(p + Vector2i(1, 0)):
				_terminal(k, Transform3D(Basis(), at + Vector3(CELL * 0.5, 0, 0)))
			if _gears.has(p + Vector2i(0, 1)):
				_terminal(k, Transform3D(Basis(Vector3.BACK, PI / 2), at - Vector3(0, CELL * 0.5, 0)))
			for d: int in [N, E, S, W]:
				var side := _side(d)
				var q := p + Vector2i(roundi(side.x), -roundi(side.y))
				if q.x >= 0 and q.y >= 0 and q.x < _grid.x and q.y < _grid.y and layout[q.y][q.x] < 0:
					_cell_a_lead(k, Transform3D(Basis(Vector3.BACK, Vector3.RIGHT.signed_angle_to(side, Vector3.BACK)), at + side * CELL * 0.5))
	if _gears.has(Vector2i(0, source_row)):
		_terminal(k, Transform3D(Basis(), cell_centre(Vector2i(0, source_row)) - Vector3(CELL * 0.5, 0, 0)))
	for o: Array in outputs:
		_terminal(k, Transform3D(Basis(), cell_centre(Vector2i(_grid.x - 1, o[0])) + Vector3(CELL * 0.5, 0, 0)))


## Where a section can meet cell A: a terminal, and its stub of cable going
## in through a grommet in the cell's side (+X of `xf`).
func _cell_a_lead(k: Kit, xf: Transform3D) -> void:
	_terminal(k, xf)
	_tube(k.on("Copper"), PackedVector3Array([xf * Vector3(0.0070, 0, WIRE_Z), xf * Vector3(0.0125, 0, WIRE_Z)]), 0.0040, 10)
	_tube(k.on("Char"), PackedVector3Array([xf * Vector3(0.0105, 0, WIRE_Z), xf * Vector3(0.0240, 0, WIRE_Z - 0.001)]), WIRE_R, 12)


func _terminal(k: Kit, xf: Transform3D) -> void:
	_box(k.on("Porcelain"), Vector3(0, 0, 0.0065), Vector3(0.0148, 0.0220, 0.0170), 0.0018, xf)
	_box(k.on("Porcelain"), Vector3(0, 0, 0.0190), Vector3(0.0128, 0.0165, 0.0100), 0.0016, xf)
	_box(k.on("Brass"), Vector3(0, 0, WIRE_Z), Vector3((CELL * 0.5 - TERMINAL_START) * 2.0, 0.0098, 0.0094), 0.0007, xf)
	_screw(k, xf * Vector3(0, 0, WIRE_Z + 0.0047), 0.0034, xf.origin.x * 41.0 + xf.origin.y * 23.0)


## The backing: painted steel, an insulating sheet behind the works, a
## folded rim, bolts, and the maker's plate.
func _panel(k: Kit) -> void:
	var w := _grid.x * CELL
	var h := _grid.y * CELL
	var x0 := -w * 0.5 - 0.215
	var x1 := w * 0.5 + 0.265
	var y0 := -h * 0.5 - 0.050
	var y1 := h * 0.5 + 0.085
	var mid := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0)
	_box(k.on("Paint"), mid + Vector3(0, 0, -0.005), Vector3(x1 - x0, y1 - y0, 0.010), 0.001)
	_box(k.on("Sheet"), Vector3(0, 0, 0.0005), Vector3(w + 0.012, h + 0.012, 0.005), 0.0008)
	const RIM := 0.022
	const DEEP := 0.075
	for s in [-1.0, 1.0]:
		_box(k.on("Paint"), Vector3(mid.x, (y0 if s < 0 else y1) + s * RIM * 0.5, DEEP * 0.5 - 0.01), Vector3(x1 - x0 + RIM * 2, RIM, DEEP), 0.003)
		_box(k.on("Paint"), Vector3((x0 if s < 0 else x1) + s * RIM * 0.5, mid.y, DEEP * 0.5 - 0.01), Vector3(RIM, y1 - y0 + 0.002, DEEP), 0.003)
	for x: float in [x0 + 0.018, x1 - 0.018]:
		for y: float in [y0 + 0.018, y1 - 0.018]:
			_bolt(k, Vector3(x, y, 0), x * 9.0 + y * 5.0)
	_box(k.on("Plate"), Vector3(0, h * 0.5 + 0.044, 0.0015), Vector3(0.43, 0.040, 0.003), 0.0008)
	for x in [-0.206, 0.206]:
		_screw(k, Vector3(x, h * 0.5 + 0.044, 0.003), 0.0026, x * 20.0)
	_label("KESTREL B-26     AUXILIARY POWER ROUTING", Vector3(0, h * 0.5 + 0.044, 0.0036), 0.0165, Color(0.80, 0.74, 0.60))


## Backup cell B: a steel can with two posts and its feed to the board.
func _cell_b(k: Kit, row: int) -> void:
	var y := cell_centre(Vector2i(0, row)).y
	var x := -_grid.x * CELL * 0.5
	var c := Vector3(x - 0.140, y - 0.045, 0)
	_box(k.on("Can"), c + Vector3(0, 0, 0.024), Vector3(0.108, 0.176, 0.048), 0.006)
	for dy in [-0.062, 0.034]:   # its two straps
		_box(k.on("Steel"), c + Vector3(0, dy, 0.0245), Vector3(0.112, 0.011, 0.051), 0.002)
		for s in [-1.0, 1.0]:
			_box(k.on("Steel"), c + Vector3(s * 0.062, dy, 0.001), Vector3(0.018, 0.011, 0.003), 0.0008)
			_screw(k, c + Vector3(s * 0.065, dy, 0.0025), 0.0030, dy * 40.0 + s)
	for s in [-1.0, 1.0]:
		var post := Transform3D(Basis(), c + Vector3(s * 0.026, 0.062, 0.048))
		Hardware.lathe(k.on("Porcelain"), [Vector2(0.004, 0.006), Vector2(0.0085, 0.006), Vector2(0.0105, 0.004), Vector2(0.0105, 0.004), Vector2(0.0105, 0.0)], 24, post)
		Hardware.lathe(k.on("Brass"), [Vector2(0, 0.017), Vector2(0.0034, 0.017), Vector2(0.0042, 0.016), Vector2(0.0042, 0.005)], 20, post)
		_nut(k, post.origin + Vector3(0, 0, 0.0105), 0.0145, 0.0055, s)
	_label("CELL B", c + Vector3(0, -0.006, 0.0486), 0.026, Color(0.78, 0.72, 0.58))
	_label("BACKUP  28 V", c + Vector3(0, -0.034, 0.0486), 0.0125, Color(0.70, 0.64, 0.51))
	var from := c + Vector3(0.026, 0.062, 0.055)
	var to := Vector3(x - 0.0100, y, WIRE_Z)
	_tube(k.on("Cable0"), HeaterPanelModel._bezier(from + Vector3(0.007, 0, 0), from + Vector3(0.045, 0.012, 0.012), to + Vector3(-0.045, 0, 0.004), to + Vector3(-0.006, 0, 0), 24), WIRE_R, 14)
	_tube(k.on("Brass"), PackedVector3Array([to + Vector3(-0.008, 0, 0), to + Vector3(0.002, 0, 0)]), 0.0050, 14)
	_box(k.on("Copper"), from + Vector3(0.003, 0, -0.001), Vector3(0.018, 0.010, 0.002), 0.0005)


## From the first dead cell's centre to the last's (negative size: none).
func _dead_rect(layout: Array) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for r in _grid.y:
		for c in _grid.x:
			if layout[r][c] <= 0:
				var at := cell_centre(Vector2i(c, r))
				lo = lo.min(Vector2(at.x, at.y))
				hi = hi.max(Vector2(at.x, at.y))
	return Rect2(lo, hi - lo) if lo.x <= hi.x else Rect2(0, 0, -1, -1)


## Main cell A, over the dead sections, after its fire: split along the lid
## where it blew, charred and blistered round that (aged_part.gdshader's
## `fire`), its wiring burnt back to the copper and metal run and set in
## beads.
func _cell_a(k: Kit, layout: Array) -> void:
	var dead := _dead_rect(layout)
	if dead.size.x < 0.0:
		return
	var mid := Vector3(dead.get_center().x, dead.get_center().y, 0)
	var size := Vector3(dead.size.x + 0.098, 0.082, 0.040)
	_box(k.on("Can"), mid + Vector3(0, 0, size.z * 0.5), size, 0.006)
	var top := size.z + 0.0002
	# The burst seam: a jagged split with its lips pushed up, black inside.
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	var line := PackedVector2Array()
	for i in 19:
		var t := i / 18.0
		line.append(Vector2(mid.x + size.x * (0.07 + 0.33 * t), mid.y - 0.010 + rng.randf_range(-0.0045, 0.0045) + 0.020 * t))
	# Each point's own sideways direction, so the lips run on unbroken.
	var across := PackedVector2Array()
	var wide := PackedFloat32Array()
	for i in line.size():
		var d := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		across.append(Vector2(-d.y, d.x))
		wide.append(0.0005 + 0.0112 * sin(PI * i / (line.size() - 1.0)) * (0.7 + 0.3 * sin(i * 2.4)))
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var na := across[i]
		var nb := across[i + 1]
		var wa := wide[i]
		var wb := wide[i + 1]
		_quad(k.on("Hole"), _v(a + na * wa, top), _v(b + nb * wb, top), _v(b - nb * wb, top), _v(a - na * wa, top), Vector3.BACK)
		for s in [-1.0, 1.0]:
			# The torn edge curls up, thin, and dies away into the can.
			var a0 := _v(a + na * wa * s, top + wa * 0.45)
			var b0 := _v(b + nb * wb * s, top + wb * 0.45)
			var side := Vector3(na.x * s, na.y * s, 0)
			_quad(k.on("Can"), a0, b0, _v(b + nb * s * wb * 1.6, top), _v(a + na * s * wa * 1.6, top), side * 0.35 + Vector3.BACK)
			_quad(k.on("Hole"), a0, b0, _v(b + nb * wb * s, top), _v(a + na * wa * s, top), -side)
	# Its windings, showing through the split: some still copper, some char.
	for i in range(4, line.size() * 2 - 6):
		var t := i * 0.5
		var on := line[floori(t)].lerp(line[mini(floori(t) + 1, line.size() - 1)], t - floorf(t))
		var reach := wide[floori(t)] * 0.93
		var lean := across[floori(t)] * reach
		_tube(k.on("BareCopper" if rng.randf() < 0.45 else "Char"), PackedVector3Array([_v(on - lean, top - 0.0008), _v(on - lean * 0.4, top + 0.0004), _v(on + lean * 0.4, top + 0.0004), _v(on + lean, top - 0.0008)]), 0.00125, 6)
	# Burnt wires sprung out through the split, their insulation gone at the
	# ends.
	for w: Array in [[6, 0.020, 0.016, 0.0021], [9, -0.008, -0.026, 0.0026], [11, 0.018, -0.021, 0.0019], [13, 0.010, 0.022, 0.0022]]:
		var from := _v(line[w[0]], top - 0.001)
		var out := Vector3(w[1], w[2], 0)
		var path := HeaterPanelModel._bezier(from, from + Vector3(0, 0, 0.013), from + out * 0.7 + Vector3(0, 0, 0.017), from + out + Vector3(0, 0, 0.005), 12)
		_tube(k.on("Char"), path.slice(0, 10), w[3], 8)
		_tube(k.on("BareCopper"), path.slice(8), float(w[3]) * 0.6, 6)
		_bead(k, path[path.size() - 1], float(w[3]) * 0.9)
	# Metal that ran and set: beads along the split, and drips off the edge.
	for i in 26:
		var on := line[rng.randi_range(2, line.size() - 3)]
		var r := rng.randf_range(0.0007, 0.0021)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		_bead(k, _v(on + Vector2(rng.randf_range(-0.004, 0.004), side * rng.randf_range(0.011, 0.022)), size.z), r)
	for i in 5:
		var x := mid.x + size.x * (0.10 + 0.065 * i) + rng.randf_range(-0.004, 0.004)
		var y := mid.y - size.y * 0.5
		var low := rng.randf_range(0.010, 0.027)
		var r := rng.randf_range(0.0013, 0.0021)
		_tube(k.on("Slag"), PackedVector3Array([Vector3(x, y + 0.012, size.z), Vector3(x, y + 0.004, size.z), Vector3(x + 0.0006, y - 0.0002, size.z - 0.005), Vector3(x, y - 0.0006, size.z - low)]), r, 8)
		_bead(k, Vector3(x, y - 0.0006, size.z - low), r * 1.6)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			_bolt(k, mid + Vector3(s * (size.x * 0.5 - 0.014), t * (size.y * 0.5 - 0.014), size.z), s * 2.0 + t)
	_label("CELL A", mid + Vector3(-size.x * 0.20, 0.010, size.z + 0.0008), 0.026, Color(0.78, 0.72, 0.58))
	_label("CRACKED - BYPASS", mid + Vector3(-size.x * 0.20, -0.017, size.z + 0.0008), 0.0135, Color(0.92, 0.24, 0.14))


## A drop of metal, set where it landed.
func _bead(k: Kit, at: Vector3, r: float) -> void:
	Hardware.lathe(k.on("Slag"), [Vector2(0, r * 0.75), Vector2(r * 0.6, r * 0.6), Vector2(r * 0.95, r * 0.2), Vector2(r, -r * 0.4)], 9, Transform3D(Basis(), at))


## An output: its cable, jewel lamp and engraved plate.
func _output(k: Kit, i: int, row: int, text: String) -> void:
	var at := cell_centre(Vector2i(_grid.x - 1, row)) + Vector3(CELL * 0.5, 0, 0)
	var lamp := at + Vector3(0.058, 0, 0)
	var from := at + Vector3(0.0085, 0, WIRE_Z)
	_tube(k.on("Brass"), PackedVector3Array([from, from + Vector3(0.007, 0, 0)]), 0.0050, 14)
	_tube(k.on("Cable%d" % (i + 1)), HeaterPanelModel._bezier(from + Vector3(0.006, 0, 0), from + Vector3(0.022, 0, 0), lamp + Vector3(-0.026, 0, 0.012), lamp + Vector3(-0.010, 0, 0.010), 14), WIRE_R, 14)
	Hardware.lathe(k.on("Zinc"), [Vector2(0.0120, 0.018), Vector2(0.0132, 0.0215), Vector2(0.0150, 0.0215), Vector2(0.0168, 0.0195), Vector2(0.0168, 0.0195),
		Vector2(0.0168, 0.004), Vector2(0.0168, 0.004), Vector2(0.0210, 0.004), Vector2(0.0218, 0.003), Vector2(0.0218, 0.0)], 40, Transform3D(Basis(), lamp))
	var jewel := _mesh_node("Output%d" % i, _lens_mesh(0.0124), lamp + Vector3(0, 0, 0.0200))
	_outputs.append(jewel)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.45, 1.0, 0.5)
	glow.light_energy = 0.35
	glow.omni_range = 0.22
	glow.position = lamp + Vector3(0, 0, 0.05)
	glow.visible = false
	add_child(glow)
	_output_lights.append(glow)
	var plate := lamp + Vector3(0.106, 0, 0)
	_box(k.on("Plate"), plate + Vector3(0, 0, 0.0015), Vector3(0.158, 0.042, 0.003), 0.0008)
	for s in [-1.0, 1.0]:
		_screw(k, plate + Vector3(s * 0.0735, 0, 0.003), 0.0022, s + i)
	_label(text, plate + Vector3(0, 0, 0.0036), 0.0145, Color(0.80, 0.74, 0.60))
	set_output(i, false)


# --------------------------------------------------------------- shapes ---

## A gear's outline (counter-clockwise), its teeth true involutes with a
## little backlash. A tooth is centred on angle 0.
static func gear_outline(teeth: int, module: float) -> PackedVector2Array:
	var pitch := teeth * module * 0.5
	var base := pitch * cos(PRESSURE)
	var tip := pitch + module * 0.95
	var root := pitch - module * 1.2
	var half_pitch := PI / (2.0 * teeth) - 0.04 * module / pitch + (tan(PRESSURE) - PRESSURE)
	var flank: Array[Vector2] = []   # (radius, half the tooth's angle there)
	var from := maxf(base, root)
	if root < base:
		flank.append(Vector2(root, half_pitch))
	for i in 5:
		var r := lerpf(from, tip, i / 4.0)
		var a := acos(clampf(base / r, -1.0, 1.0))
		flank.append(Vector2(r, maxf(half_pitch - (tan(a) - a), 0.002)))
	var out := PackedVector2Array()
	for t in teeth:
		var c := TAU * t / teeth
		for f in flank:
			out.append(Vector2.from_angle(c - f.y) * f.x)
		for j in range(flank.size() - 1, -1, -1):
			out.append(Vector2.from_angle(c + flank[j].y) * flank[j].x)
	return out


## A flat plate cut to `outline` (counter-clockwise), from z0 up to z1, with
## a round hole of radius `inner`, its top edge broken by `bevel`.
static func _plate(m: Hardware.Mesher, outline: PackedVector2Array, z0: float, z1: float, inner: float, bevel: float) -> void:
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if a.is_equal_approx(b):
			continue
		var d := b - a
		var n := Vector3(d.y, -d.x, 0).normalized()
		var a1 := a - a.normalized() * bevel
		var b1 := b - b.normalized() * bevel
		_quad(m, _v(a, z0), _v(b, z0), _v(b, z1 - bevel), _v(a, z1 - bevel), n)
		_quad(m, _v(a, z1 - bevel), _v(b, z1 - bevel), _v(b1, z1), _v(a1, z1), (n + Vector3.BACK).normalized())
		_quad(m, _v(a1, z1), _v(b1, z1), _v(b.normalized() * inner, z1), _v(a.normalized() * inner, z1), Vector3.BACK)


static func _v(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


static func _quad(m: Hardware.Mesher, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var nn := n.normalized()
	m.tri(a, b, c, nn, nn, nn, Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), nn)
	m.tri(a, c, d, nn, nn, nn, Vector2.ZERO, Vector2(1, 1), Vector2(0, 1), nn)


## A box with its edges broken by `e`.
static func _box(m: Hardware.Mesher, c: Vector3, s: Vector3, e: float, xf := Transform3D.IDENTITY) -> void:
	var h := s * 0.5
	var at := func(face: int, sg: Vector3) -> Vector3:
		var q := Vector3.ZERO
		for i in 3:
			q[i] = sg[i] * (h[i] - (0.0 if i == face else e))
		return xf * (c + q)
	for f in 3:
		var u := (f + 1) % 3
		var w := (f + 2) % 3
		for sf in [-1.0, 1.0]:
			var pts := []
			for q in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var sg := Vector3.ZERO
				sg[f] = sf
				sg[u] = q[0]
				sg[w] = q[1]
				pts.append(at.call(f, sg))
			var n := Vector3.ZERO
			n[f] = sf
			_quad(m, pts[0], pts[1], pts[2], pts[3], xf.basis * n)
			# The edge between this face and the next axis's.
			for su in [-1.0, 1.0]:
				var a := Vector3.ZERO
				a[f] = sf
				a[u] = su
				a[w] = -1.0
				var b := a
				b[w] = 1.0
				var ne := Vector3.ZERO
				ne[f] = sf
				ne[u] = su
				_quad(m, at.call(f, a), at.call(f, b), at.call(u, b), at.call(u, a), xf.basis * ne)
	for i in 8:
		var sg := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		var n := (xf.basis * sg).normalized()
		m.tri(at.call(0, sg), at.call(1, sg), at.call(2, sg), n, n, n, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, n)


## A round tube along a path that keeps roughly to the board's plane, its
## ends closed.
static func _tube(m: Hardware.Mesher, pts: PackedVector3Array, r: float, segs: int) -> void:
	var rows := []
	var mids := PackedVector3Array()
	var last := pts.size() - 1
	for i in pts.size():
		var t := (pts[mini(i + 1, last)] - pts[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3.BACK).normalized()
		var up := side.cross(t).normalized()
		var ring := PackedVector3Array()
		var centre := PackedVector3Array()
		for k in segs:
			var a := TAU * k / segs
			ring.append(pts[i] + (side * cos(a) + up * sin(a)) * r)
			centre.append(pts[i])
		if i == 0:
			rows.append_array([centre, ring])
			mids.append_array([pts[i], pts[i]])
		rows.append(ring)
		mids.append(pts[i])
		if i == last:
			rows.append_array([ring, centre])
			mids.append_array([pts[i], pts[i]])
	var count := rows.size()
	var t0 := pts[1] - pts[0]
	var t1 := pts[last] - pts[last - 1]
	m.grid(rows, true, func(c: Vector3, j: int) -> Vector3:
		if j == 0:
			return -t0
		if j == count - 2:
			return t1
		return c - (mids[j] + mids[j + 1]) * 0.5)


## A slotted cheese-head screw standing on `at`, its slot turned by `turn`.
func _screw(k: Kit, at: Vector3, r: float, turn: float) -> void:
	var h := r * 0.62
	Hardware.lathe(k.on("Zinc"), [Vector2(0, h), Vector2(r * 0.80, h), Vector2(r * 0.95, h * 0.86), Vector2(r, h * 0.62), Vector2(r, h * 0.62), Vector2(r, -0.0003)],
		18, Transform3D(Basis(), at))
	var b := Basis(Vector3.BACK, turn)
	var x := b.x * r * 0.88
	var y := b.y * r * 0.13
	var c := at + Vector3(0, 0, h + 0.00008)
	_quad(k.on("Hole"), c - x - y, c + x - y, c + x + y, c - x + y, Vector3.BACK)


func _nut(k: Kit, at: Vector3, across: float, h: float, turn: float) -> void:
	var one := Hardware.Mesher.new()
	Hardware.hex_nut(one, across, h, across * 0.28)
	var xf := Transform3D(Basis(Vector3.BACK, turn), at)
	var m := k.on("Zinc")
	for v in one.v:
		m.v.append(xf * v)
	for n in one.n:
		m.n.append(xf.basis * n)
	m.uv.append_array(one.uv)


## A hex nut on a stud end, over a washer.
func _bolt(k: Kit, at: Vector3, turn: float) -> void:
	Hardware.lathe(k.on("Zinc"), [Vector2(0, 0.0012), Vector2(0.0092, 0.0012), Vector2(0.0092, 0.0012), Vector2(0.0092, 0)], 28, Transform3D(Basis(), at))
	_nut(k, at + Vector3(0, 0, 0.0039), 0.0125, 0.0054, turn)
	Hardware.lathe(k.on("Steel"), [Vector2(0, 0.0086), Vector2(0.0028, 0.0086), Vector2(0.0036, 0.0078), Vector2(0.0036, 0.001)], 18, Transform3D(Basis(), at))


## A faceted glass dome of radius `r`, its rim at z 0.
func _lens_mesh(r: float) -> ArrayMesh:
	var m := Hardware.Mesher.new()
	var prof := []
	for i in 7:
		var a := PI / 2 * i / 6.0
		prof.append(Vector2(sin(a) * r, cos(a) * r * 0.72))
	Hardware.lathe(m, prof, 24)
	return m.commit(_mats["NeonOff"])


func _mesh_node(name_: String, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	mi.position = at
	add_child(mi)
	return mi


## Lettering `height` metres tall, painted on (it takes the light).
func _label(text: String, at: Vector3, height: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = LETTERING
	l.font_size = 96
	l.outline_size = 0
	l.pixel_size = height / 96.0
	l.modulate = color.darkened(0.10)   # faded with the rest
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.position = at
	add_child(l)


# ------------------------------------------------------------ materials ---

func _make_materials() -> void:
	if not _mats.is_empty():
		return
	const TARNISH := Color(0.25, 0.23, 0.13)
	_mats = {
		# Turned and cut metal. Brass gone brown, steel gone black and red.
		"Brass": _aged(Color(0.41, 0.325, 0.19), 1.0, 0.60, {"rust": 0.56, "tone": TARNISH, "grime": 0.88, "wear": 0.75}),
		"Copper": _aged(Color(0.46, 0.26, 0.17), 1.0, 0.54, {"rust": 0.36, "tone": Color(0.20, 0.27, 0.20), "grime": 0.60, "wear": 0.7}),
		"Zinc": _aged(Color(0.40, 0.39, 0.36), 0.9, 0.60, {"rust": 0.60, "grime": 0.70, "wear": 0.6}),
		"Steel": _aged(Color(0.27, 0.26, 0.24), 0.9, 0.62, {"rust": 0.72, "grime": 0.70, "wear": 0.7}),
		"DarkMetal": _aged(Color(0.09, 0.085, 0.08), 0.6, 0.70, {"rust": 0.45, "grime": 0.7, "wear": 0.3}),
		"Oxide": _aged(Color(0.12, 0.115, 0.11), 0.7, 0.58, {"rust": 0.35, "grime": 0.35, "wear": 0.8, "vary": 0.0}),
		"RedPaint": _aged(Color(0.34, 0.045, 0.03), 0.0, 0.62, {"painted": 1.0, "rust": 0.25, "grime": 0.35, "wear": 0.6, "vary": 0.0}),
		# The box itself.
		"Paint": _aged(Color(0.135, 0.150, 0.130), 0.0, 0.74, {"painted": 1.0, "rust": 0.60, "runs": 1.0, "grime": 0.62, "wear": 0.7}),
		"Can": _aged(Color(0.165, 0.155, 0.125), 0.0, 0.70, {"painted": 1.0, "rust": 0.58, "runs": 0.8, "grime": 0.55, "wear": 0.7}),
		"Plate": _aged(Color(0.055, 0.053, 0.050), 0.1, 0.66, {"painted": 1.0, "rust": 0.30, "runs": 0.4, "grime": 0.35, "wear": 0.5}),
		# What doesn't rust.
		"Sheet": _aged(Color(0.075, 0.066, 0.056), 0.0, 0.80, {"grime": 0.75, "wear": 0.0}),
		"Phenolic": _aged(Color(0.15, 0.080, 0.045), 0.0, 0.62, {"grime": 0.55, "wear": 0.0}),
		"Porcelain": _aged(Color(0.46, 0.41, 0.31), 0.0, 0.52, {"grime": 0.65, "wear": 0.0}),
		"Rubber": _aged(Color(0.035, 0.034, 0.032), 0.0, 0.85, {"grime": 0.4, "wear": 0.0}),
		"Char": _aged(Color(0.022, 0.020, 0.018), 0.0, 0.95, {"grime": 0.3, "wear": 0.0}),
		"Slag": _aged(Color(0.24, 0.20, 0.16), 0.8, 0.55, {"rust": 0.35, "grime": 0.35, "wear": 0.0, "burns": 0.0}),
		"BareCopper": _aged(Color(0.62, 0.33, 0.20), 0.9, 0.46, {"grime": 0.35, "wear": 0.0, "burns": 0.0}),
		"Hole": _plain(Color(0.008, 0.008, 0.008), 1.0),
		"NeonOff": _glass(Color(0.13, 0.05, 0.022), Color.BLACK, 0.0),
		"NeonOn": _glass(Color(0.9, 0.36, 0.10), Color(1.0, 0.36, 0.07), 2.2),
		"JewelOff": _glass(Color(0.02, 0.065, 0.028), Color.BLACK, 0.0),
		"JewelOn": _glass(Color(0.3, 0.8, 0.35), Color(0.20, 0.95, 0.28), 1.8),
	}
	for i in CABLES.size():
		_mats["Cable%d" % i] = _aged(CABLES[i].darkened(0.15), 0.0, 0.82, {"grime": 0.60, "wear": 0.0})
	_mats["Cable"] = _mats["Cable0"]


## A part that's been in here for decades (aged_part.gdshader). `o`: rust,
## runs, grime, wear and painted, 0 to 1; tone, the rust's colour; vary, 0 for
## the same dirt wherever the part is. The board's own `rust` and `grime`
## scale the lot.
func _aged(color: Color, metal: float, rough: float, o: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = AGED
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("rust", clampf(float(o.get("rust", 0.0)) * rust, 0.0, 1.0))
	m.set_shader_parameter("grime", clampf(float(o.get("grime", 0.5)) * grime, 0.0, 1.0))
	m.set_shader_parameter("rust_tone", o.get("tone", Color(0.37, 0.225, 0.125)))
	for k: String in ["runs", "wear", "painted"]:
		m.set_shader_parameter(k, float(o.get(k, 0.0)))
	m.set_shader_parameter("burns", float(o.get("burns", 1.0)) * float(o.get("vary", 1.0)))
	m.set_shader_parameter("vary", float(o.get("vary", 1.0)))
	return m


static func _plain(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


static func _glass(color: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var m := _plain(color, 0.32)
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = energy
	return m
