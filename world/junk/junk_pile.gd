@tool
class_name JunkPile
extends Node3D

## A heap of salvage: machine parts from the Kestrel and whatever else came
## down with her, dropped one on top of another into a rough mound.
##
## The parts are the user's greeble kit (world/junk/junk_parts.glb, 39
## pieces, see world/junk/README.md). Each pile picks some of them, biggest
## first, gives each a random turn and tilt and drops it onto what's already
## there: a height grid under the pile records the top of every part placed,
## and the next one comes to rest on its highest point beneath it. The
## pile settles where it lands, so the same seed always gives the same heap.
##
## Coordinates: the node sits on the ground; +Y up, parts spread round its
## origin. Built at runtime in _ready() (children have no owner), so a saved
## scene holds only this node and its exported values.
##
## Group "salvage_pile": for the salvaging that will come later.

## Build it in the editor too (it's always built in the game).
@export var preview_in_editor := false:
	set(value):
		preview_in_editor = value
		if is_inside_tree() and Engine.is_editor_hint():
			_rebuild()
@export var seed := 1
## Parts in the heap.
@export_range(1, 80) var count := 44
## Height of the heap at its middle (metres; 1.8 is about six feet).
@export var height := 1.8
## The heap's buried core, as a share of its height: a mound of earth and
## crushed scrap under the parts, so it takes dozens rather than hundreds
## of them to make a heap this size. 0: no core.
@export_range(0.0, 0.9) var core := 0.8
## Where parts are dropped, as a share of the core's radius (1: all over
## it; less piles them up in the middle).
@export var spread := 0.9
## Overall size of the parts (1 = the kit's own scale, about 0.4-1.4 m).
@export var part_scale := 1.15
## Parts lying loose round the foot of the heap, flat on the ground.
@export_range(0, 30) var strays := 6
## How far parts sink into what's beneath them (metres): settles them in.
@export var settle := 0.04

const PARTS_PATH := "res://world/junk/junk_parts.glb"
const CORE_MATERIAL := "res://world/materials/dirt.tres"
const SHADER := preload("res://world/junk/junk_metal.gdshader")
const TEXTURES := ["res://world/junk/junk_parts_0.jpg", "res://world/junk/junk_parts_1.jpg",
	"res://world/junk/junk_parts_2.jpg"]
## Height grid cell (metres).
const CELL := 0.08
## Vertices sampled per part for the drop (enough to find where it rests).
const SAMPLES := 400
## Slope of the core's sides (tan of the angle junk and earth stay at,
## about 37 degrees).
const REPOSE := 0.75
## The parts on top add about this much to the core's height.
const COVER := 0.5
## How far above the core a part's underside may rest.
const OUTLINE := 0.35
## Share of a part's points that must be clear of the heap beneath it.
const SUPPORT := 0.9

## Shared across every pile: name -> {mesh, points (PackedVector3Array)}.
static var _kit := {}
static var _names: Array[String] = []
## Weathered metal (junk_metal.gdshader), one per ground height.
static var _materials := {}

var _material: ShaderMaterial
var _grid := PackedFloat32Array()
## The highest of each cell and its neighbours (what _rest_height() asks,
## tens of thousands of times a pile), kept up by _raise().
var _tall := PackedFloat32Array()
var _grid_n := 0
var _grid_half := 0.0


func _ready() -> void:
	add_to_group("salvage_pile")
	if Engine.is_editor_hint() and not preview_in_editor:
		return
	_build()


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	if preview_in_editor:
		_build()


static func _load_kit() -> void:
	if not _kit.is_empty():
		return
	var scene := (load(PARTS_PATH) as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("part_*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var step := maxi(1, verts.size() / SAMPLES)
		var pts := PackedVector3Array()
		for i in range(0, verts.size(), step):
			pts.append(verts[i])
		_kit[String(mi.name)] = {"mesh": mesh, "points": pts, "aabb": mesh.get_aabb()}
		_names.append(String(mi.name))
	_names.sort()
	scene.free()


func _build() -> void:
	_load_kit()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_grid_half = height / REPOSE + 3.0
	_grid_n = int(ceil(_grid_half * 2.0 / CELL))
	_grid = PackedFloat32Array()
	_grid.resize(_grid_n * _grid_n)
	_grid.fill(0.0)
	_tall = _grid.duplicate()

	# Pick the parts: every kind at most twice, then biggest first, so the
	# heavy pieces make the base and the small ones fill in on top.
	var pool: Array[String] = []
	pool.append_array(_names)
	pool.append_array(_names)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var picks: Array[Dictionary] = []
	for i in mini(count + strays, pool.size()):
		var s := part_scale * rng.randf_range(0.85, 1.15)
		var size: Vector3 = (_kit[pool[i]]["aabb"] as AABB).size * s
		picks.append({"name": pool[i], "scale": s, "bulk": size.x * size.y * size.z})
	var heap := picks.slice(0, count)
	var loose := picks.slice(count)
	heap.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["bulk"] > b["bulk"])

	var ground := snappedf(global_position.y, 0.01) if is_inside_tree() else 0.0
	if not _materials.has(ground):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("albedo_tex", load(TEXTURES[0]))
		m.set_shader_parameter("metal_rough_tex", load(TEXTURES[1]))
		m.set_shader_parameter("normal_tex", load(TEXTURES[2]))
		m.set_shader_parameter("ground_y", ground)
		_materials[ground] = m
	_material = _materials[ground]

	var body := StaticBody3D.new()
	body.name = "Collision"
	add_child(body)
	var parts := Node3D.new()
	parts.name = "Parts"
	add_child(parts)
	if core > 0.0:
		_build_core(rng, body)

	# Dropped all over the core, evenly by area, then settled.
	var reach := (height - COVER) * maxf(core, 0.3) / REPOSE + 0.4
	for i in heap.size():
		var p: Dictionary = heap[i]
		var ang := rng.randf() * TAU
		var at := Vector2(cos(ang), sin(ang)) * reach * sqrt(rng.randf()) * spread
		_drop(parts, body, p, _pose(rng, 0.4, 0.05 if i < heap.size() / 3 else 0.18), at)
	for p: Dictionary in loose:
		var ang := rng.randf() * TAU
		var r := height / REPOSE + rng.randf_range(0.2, 1.2)
		_drop(parts, body, p, _pose(rng, 0.12, 0.0), Vector2(cos(ang), sin(ang)) * r)


## A random resting orientation: mostly lying as modelled (flat side down),
## turned at random, tipped up to `tilt` radians; now and then on its side.
func _pose(rng: RandomNumberGenerator, tilt: float, side_chance: float) -> Basis:
	var b := Basis()
	if rng.randf() < side_chance:
		b = Basis(Vector3.RIGHT if rng.randf() < 0.5 else Vector3.BACK, PI / 2 * (1.0 if rng.randf() < 0.5 else -1.0))
	elif rng.randf() < 0.12:
		b = Basis(Vector3.RIGHT, PI)  # upside down
	var axis := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))
	if axis.length() > 0.01:
		b = Basis(axis.normalized(), rng.randf_range(0.0, tilt)) * b
	return Basis(Vector3.UP, rng.randf() * TAU) * b


## Drops a part at `at` (x, z) onto the grid and adds it to the pile.
func _drop(parts: Node3D, body: StaticBody3D, p: Dictionary, basis: Basis, at: Vector2) -> void:
	var kit: Dictionary = _kit[p["name"]]
	var b := basis.scaled(Vector3.ONE * float(p["scale"]))
	var pts: PackedVector3Array = kit["points"]
	var placed := PackedVector3Array()
	placed.resize(pts.size())
	for k in pts.size():
		placed[k] = b * pts[k]
	# A part caught up on others higher than the heap's outline (the core's
	# shape, raised a little) would topple: roll it outward until it's
	# under the outline, or on the ground.
	var bottom := INF
	for v in placed:
		bottom = minf(bottom, v.y)
	var out := at.normalized() if at.length() > 0.01 else Vector2.RIGHT
	var rest := _rest_height(placed, at)
	for step in 50:
		if rest + bottom <= maxf(0.03, _outline(at.length())):
			break
		at += out * 0.12
		rest = _rest_height(placed, at)
	rest -= settle
	var origin := Vector3(at.x, rest, at.y)
	for v in placed:
		_raise(at.x + v.x, at.y + v.z, rest + v.y)

	var mi := MeshInstance3D.new()
	mi.name = p["name"]
	mi.mesh = kit["mesh"]
	mi.material_override = _material
	mi.transform = Transform3D(b, origin)
	parts.add_child(mi)

	var box := AABB(kit["aabb"])
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size * 0.9 * float(p["scale"])
	cs.shape = shape
	cs.transform = Transform3D(basis, origin + b * box.get_center())
	body.add_child(cs)


## Height at which the part rests on the heap: the lowest at which nearly
## all its points are clear of what's beneath. A few points may push into
## it (thin spikes of other parts poke through gaps instead of holding the
## part up in the air, as they would if it could tip off them).
func _rest_height(placed: PackedVector3Array, at: Vector2) -> float:
	var need := PackedFloat32Array()
	need.resize(placed.size())
	# (The pile's busiest loop: _tall, except at the grid's edge.)
	for k in placed.size():
		var v := placed[k]
		var i := int((at.x + v.x + _grid_half) / CELL)
		var j := int((at.y + v.z + _grid_half) / CELL)
		var inside := i > 0 and j > 0 and i < _grid_n - 1 and j < _grid_n - 1
		need[k] = (_tall[j * _grid_n + i] if inside else _height(at.x + v.x, at.y + v.z)) - v.y
	need.sort()
	return need[int((need.size() - 1) * SUPPORT)]


## The buried core: a rough low mound (rings of points round the middle,
## heights jittered), raised into the height grid so parts land on it.
func _build_core(rng: RandomNumberGenerator, body: StaticBody3D) -> void:
	const RINGS := 7
	const AROUND := 18
	var top := (height - COVER) * core
	var radius := top / REPOSE + 0.4
	var ring_pts: Array[PackedVector3Array] = []
	var jitter := PackedFloat32Array()
	for k in AROUND:
		jitter.append(rng.randf_range(0.8, 1.2))
	for i in RINGS + 1:
		var t := float(i) / RINGS
		var ring := PackedVector3Array()
		for k in AROUND:
			var a := TAU * k / AROUND
			var r := radius * t * jitter[k] * (1.0 if i < RINGS else 1.0)
			var h := top * pow(maxf(0.0, 1.0 - t * t), 0.7)
			h = maxf(-0.05, h + (rng.randf_range(-0.12, 0.12) if 0 < i and i < RINGS else 0.0))
			if i == RINGS:
				h = -0.08
			ring.append(Vector3(cos(a) * r, h, sin(a) * r))
		ring_pts.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RINGS:
		for k in AROUND:
			var k2 := (k + 1) % AROUND
			var a := ring_pts[i][k]
			var b := ring_pts[i][k2]
			var c := ring_pts[i + 1][k]
			var d := ring_pts[i + 1][k2]
			# Clockwise seen from above (Godot's front faces).
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(b)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(d)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Core"
	mi.mesh = mesh
	mi.material_override = load(CORE_MATERIAL)
	add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	# Into the grid: sample the mound's surface.
	var faces := mesh.get_faces()
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		for u in 11:
			for v in 11 - u:
				var w := 10 - u - v
				var q := (a * u + b * v + c * w) / 10.0
				_raise(q.x, q.z, q.y)


## The heap's outline at `r` metres from the middle: the core's profile
## raised by OUTLINE (the highest a part's underside may rest).
func _outline(r: float) -> float:
	var top := (height - COVER) * core
	var radius := top / REPOSE + 0.4
	var t := r / radius
	return (top * pow(maxf(0.0, 1.0 - t * t), 0.7) if t < 1.0 else 0.0) + OUTLINE * (1.0 - smoothstep(0.8, 1.3, t))


func _cell(x: float, z: float) -> int:
	var i := int((x + _grid_half) / CELL)
	var j := int((z + _grid_half) / CELL)
	if i < 0 or j < 0 or i >= _grid_n or j >= _grid_n:
		return -1
	return j * _grid_n + i


## Top of the heap at (x, z): the highest of this cell and its neighbours,
## so thin parts can't slip between the sampled points beneath them.
func _height(x: float, z: float) -> float:
	var h := 0.0
	for dz in [-CELL, 0.0, CELL]:
		for dx in [-CELL, 0.0, CELL]:
			var c := _cell(x + dx, z + dz)
			if c >= 0:
				h = maxf(h, _grid[c])
	return h


func _raise(x: float, z: float, y: float) -> void:
	var c := _cell(x, z)
	if c < 0 or y <= _grid[c]:
		return
	_grid[c] = y
	var i := c % _grid_n
	var j := c / _grid_n
	for dj in range(maxi(j - 1, 0), mini(j + 2, _grid_n)):
		for di in range(maxi(i - 1, 0), mini(i + 2, _grid_n)):
			var n := dj * _grid_n + di
			if y > _tall[n]:
				_tall[n] = y
