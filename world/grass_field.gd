extends Node3D

## A field of flowing low-poly grass (tufts from world/grass_tuft.gd, wind in
## world/grass.gdshader). Where it grows and how tall comes from
## `density_map`: red = how thick (0..1), green = how tall, covering a square
## `area_size` metres across centred on this node. The field is split into
## chunks (one MultiMesh per tuft shape per chunk) so off-screen and distant
## chunks are culled; blades sink into the ground towards `view_distance`.
## Built when the scene starts; no collision.

@export var density_map: Texture2D
@export var area_size := 200.0
@export var chunk_size := 16.0
## Tufts per square metre where the map is fully red (the main quality knob).
@export_range(0.1, 10.0) var density := 8.0
@export var min_height := 0.25
@export var max_height := 1.4
## Grass is drawn out to here (metres from the camera).
@export var view_distance := 38.0
@export var seed := 4023
## Grow on the rolling ground east of the crash site (world/east_terrain.gd)
## instead of flat ground.
@export var follow_terrain := false
## Grow on another height field instead: a script with a static
## height(x, z) in the parent's coordinates (world/gusts/gusts_terrain.gd).
## Such a field leaves the forest floor's grass maps alone.
@export var height_source: Script

## Beyond view_distance, a sparse layer of simple tufts carries on out to
## here (0: none), so the meadow doesn't stop at bare ground. It grows up
## as the blades sink. Made at run time as a child GrassField (far_layer).
## Unlike the blades it isn't streamed: every chunk is built once, in the
## background as the scene starts (nearest first), and kept, so nothing is
## built or freed while riding about.
@export var far_distance := 110.0
## Tufts per square metre in the far layer, where the map is fully red.
@export_range(0.0, 4.0) var far_density := 0.8
@export_group("Wind")
@export var wind_direction := Vector2(1.0, 0.35):
	set(v):
		wind_direction = v
		_set_param("wind_direction", v)
@export_range(0.0, 2.0) var wind_strength := 0.55:
	set(v):
		wind_strength = v
		_set_param("wind_strength", v)
@export_range(0.0, 10.0) var wind_speed := 2.4:
	set(v):
		wind_speed = v
		_set_param("wind_speed", v)
@export_range(1.0, 60.0) var wave_scale := 14.0:
	set(v):
		wave_scale = v
		_set_param("wave_scale", v)
@export_range(0.0, 2.0) var gust_strength := 0.7:
	set(v):
		gust_strength = v
		_set_param("gust_strength", v)
@export_range(5.0, 200.0) var gust_scale := 45.0:
	set(v):
		gust_scale = v
		_set_param("gust_scale", v)
@export_range(0.0, 1.0) var flutter := 0.12:
	set(v):
		flutter = v
		_set_param("flutter", v)

const Tuft := preload("res://world/grass_tuft.gd")
const Terrain := preload("res://world/east_terrain.gd")
## Tuft shapes: [seed, short]. Short ones go where the map says low grass.
const SHAPES := [[7, false], [21, false], [33, false], [5, true], [12, true]]

var material: ShaderMaterial
var _player: Node3D
var _map := PackedByteArray()
var _map_w := 1
var _map_h := 1
var _meshes := []
var _built := {}  # Vector2i chunk -> Array of its MultiMeshInstance3Ds
var _pending: Array[Vector2i] = []
var _sorted_at := Vector2(INF, INF)
## The chunk being worked out on a worker thread (Vector2i(-1, -1) when none),
## its task and its result (one instance buffer per tuft shape).
var _job_chunk := Vector2i(-1, -1)
var _job_task := -1
var _job_bufs := []
var _origin := Vector3.ZERO
## No grass inside these: (x, z, radius) in this field's frame, from the
## nodes in group "no_grass" (meta "no_grass_radius"), e.g. the greenhouse's
## floor (world/greenhouse.gd).
var _holes: Array[Vector3] = []
## True for the far layer (made by the main field, _make_far_layer()).
var far_layer := false
var _near_distance := 0.0
## The ground (world/forest_floor.gdshader) that shows this field's grass as
## a grassy carpet: its material and which of its two slots this field uses
## (the east forest's field, which follows the terrain, uses b).
const GROUND_MAT := "res://world/materials/ground.tres"


func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://world/grass.gdshader")
	for p in ["wind_direction", "wind_strength", "wind_speed", "wave_scale", "gust_strength", "gust_scale", "flutter"]:
		material.set_shader_parameter(p, get(p))
	if far_layer:
		material.set_shader_parameter("fade_start", view_distance - 25.0)
		material.set_shader_parameter("fade_end", view_distance)
		material.set_shader_parameter("appear_start", _near_distance - 12.0)
		material.set_shader_parameter("appear_end", _near_distance - 2.0)
	else:
		material.set_shader_parameter("fade_start", view_distance - 10.0)
		material.set_shader_parameter("fade_end", view_distance)
		_show_on_ground()
		_make_far_layer()
	_build.call_deferred()
	# Darken with the day-night cycle like the rest of the world.
	var clock := get_tree().get_first_node_in_group("day_night")
	if clock and "_tinted" in clock:
		clock._tinted.append(material)


func _set_param(p: String, v: Variant) -> void:
	if material:
		material.set_shader_parameter(p, v)
	for c in get_children():
		if c.get("far_layer") == true:
			c.call("_set_param", p, v)


## The far layer: the same field, sparser, simpler tufts, from where the
## blades end out to far_distance.
func _make_far_layer() -> void:
	if far_distance <= view_distance or far_density <= 0.0:
		return
	var far := Node3D.new()
	far.name = "Far"
	far.set_script(get_script())
	far.set("far_layer", true)
	far.set("_near_distance", view_distance)
	for p in ["density_map", "area_size", "min_height", "max_height", "follow_terrain", "height_source",
			"wind_direction", "wind_strength", "wind_speed", "wave_scale", "gust_strength", "gust_scale", "flutter"]:
		far.set(p, get(p))
	far.set("chunk_size", 48.0)
	far.set("density", far_density)
	far.set("view_distance", far_distance)
	far.set("far_distance", 0.0)
	far.set("seed", seed + 1)
	add_child(far)


## Tells the ground where this field's grass grows (world/forest_floor.gdshader).
func _show_on_ground() -> void:
	if height_source or not density_map or not ResourceLoader.exists(GROUND_MAT):
		return
	var gm := load(GROUND_MAT) as ShaderMaterial
	if gm == null:
		return
	var slot := "b" if follow_terrain else "a"
	var corner := global_position - Vector3(area_size, 0.0, area_size) * 0.5
	gm.set_shader_parameter("grass_map_" + slot, density_map)
	gm.set_shader_parameter("grass_rect_" + slot, Vector4(corner.x, corner.z, area_size, 0.0))
	for p in ["wind_direction", "wind_speed", "wave_scale", "gust_scale"]:
		gm.set_shader_parameter(p, get(p))


func _build() -> void:
	if not density_map:
		return
	var img := density_map.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	_map = img.get_data()
	_map_w = img.get_width()
	_map_h = img.get_height()
	for s in SHAPES:
		if far_layer:
			_meshes.append(Tuft.build_far(7 if not s[1] else 5, 0.8 if not s[1] else 0.6, s[0], s[1]))
		else:
			_meshes.append(Tuft.build(22 if not s[1] else 16, 0.62 if not s[1] else 0.5, s[0], s[1]))
	_origin = position if not far_layer else (get_parent() as Node3D).position
	for n in get_tree().get_nodes_in_group("no_grass"):
		if n is Node3D:
			var at := to_local((n as Node3D).global_position)
			_holes.append(Vector3(at.x, at.z, float(n.get_meta("no_grass_radius", 0.0))))
	if height_source:
		height_source.call("height", 0.0, 0.0)  # likewise
	elif follow_terrain:
		Terrain.height(0.0, 0.0)  # its noise is set up here, not on a worker
	# What's around the camera right away; the rest streams in (_process).
	# (The far layer always streams, a chunk at a time, off the main thread:
	# it's far off, so it can come in over the first second or so.)
	_stream(9999 if not far_layer else 1)


## Chunks are built when the camera comes within reach of them and freed
## once it is well past (they're the same each time, from the seed), so only
## the grass around the camera exists. Builds up to `budget` chunks, nearest
## first.
func _stream(budget: int) -> void:
	if _map.is_empty():
		return
	if far_layer:
		_stream_far()
		return
	var cam := get_viewport().get_camera_3d()
	var eye := to_local(cam.global_position) if cam else Vector3.ZERO
	var at := Vector2(eye.x, eye.z)
	var reach := view_distance + chunk_size
	var moved := _sorted_at.distance_to(at)
	if moved > chunk_size * 0.25:
		# After a jump (a load, a teleport) fill in round the camera at once.
		if moved > reach and not far_layer:
			budget = 9999
		_sorted_at = at
		var half := area_size / 2.0
		var n := int(ceil(area_size / chunk_size))
		# Free chunks left well behind.
		for c: Vector2i in _built.keys():
			if _centre(c).distance_to(at) > reach + chunk_size:
				for mmi: Node in _built[c]:
					mmi.queue_free()
				_built.erase(c)
		# Queue the missing ones in reach, nearest first.
		_pending.clear()
		var lo := Vector2i(clampi(int(floor((at.x - reach + half) / chunk_size)), 0, n - 1), clampi(int(floor((at.y - reach + half) / chunk_size)), 0, n - 1))
		var hi := Vector2i(clampi(int(floor((at.x + reach + half) / chunk_size)), 0, n - 1), clampi(int(floor((at.y + reach + half) / chunk_size)), 0, n - 1))
		for cz in range(lo.y, hi.y + 1):
			for cx in range(lo.x, hi.x + 1):
				var c := Vector2i(cx, cz)
				if not _built.has(c) and _centre(c).distance_to(at) <= reach:
					_pending.append(c)
		_pending.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
			return _centre(p).distance_squared_to(at) < _centre(q).distance_squared_to(at))
	# At the start or after a jump: build what's in reach right away.
	if budget > 1:
		while budget > 0 and not _pending.is_empty():
			var c: Vector2i = _pending.pop_front()
			if not _built.has(c) and c != _job_chunk:
				_built[c] = _make_chunk(c, _chunk_buffers(c))
				budget -= 1
		return
	# Walking about: one chunk at a time is worked out on a worker thread,
	# so building grass never holds up a frame.
	if _job_task >= 0:
		if not WorkerThreadPool.is_task_completed(_job_task):
			return
		WorkerThreadPool.wait_for_task_completion(_job_task)
		_job_task = -1
		var c := _job_chunk
		_job_chunk = Vector2i(-1, -1)
		if not _built.has(c) and _centre(c).distance_to(at) <= reach + chunk_size:
			_built[c] = _make_chunk(c, _job_bufs)
		_job_bufs = []
	while not _pending.is_empty():
		var c: Vector2i = _pending.pop_front()
		if not _built.has(c):
			_job_chunk = c
			_job_task = WorkerThreadPool.add_task(func() -> void: _job_bufs = _chunk_buffers(c), false, "grass chunk")
			return


## The far layer: all its chunks, built one at a time on a worker thread,
## nearest the camera first, and then kept (no frees, no rebuilds).
var _far_queued := false

func _stream_far() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := to_local(cam.global_position) if cam else Vector3.ZERO
	var at := Vector2(eye.x, eye.z)
	if not _far_queued:
		_far_queued = true
		var n := int(ceil(area_size / chunk_size))
		for cz in n:
			for cx in n:
				_pending.append(Vector2i(cx, cz))
		_sorted_at = Vector2(INF, INF)
	if _pending.is_empty() and _job_task < 0:
		set_process(false)
		return
	# Nearest first, re-sorted as the camera moves.
	if _sorted_at.distance_to(at) > chunk_size:
		_sorted_at = at
		_pending.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
			return _centre(p).distance_squared_to(at) < _centre(q).distance_squared_to(at))
	if _job_task >= 0:
		if not WorkerThreadPool.is_task_completed(_job_task):
			return
		WorkerThreadPool.wait_for_task_completion(_job_task)
		_job_task = -1
		_built[_job_chunk] = _make_chunk(_job_chunk, _job_bufs)
		_job_chunk = Vector2i(-1, -1)
		_job_bufs = []
	if not _pending.is_empty():
		var c: Vector2i = _pending.pop_front()
		_job_chunk = c
		_job_task = WorkerThreadPool.add_task(func() -> void: _job_bufs = _chunk_buffers(c), false, "far grass chunk")


func _centre(c: Vector2i) -> Vector2:
	var half := area_size / 2.0
	return Vector2(-half + (c.x + 0.5) * chunk_size, -half + (c.y + 0.5) * chunk_size)


## A chunk's tufts: one MultiMesh buffer per tuft shape (empty for shapes
## it has none of). Safe to run on a worker thread: it only reads.
func _chunk_buffers(c: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, c.x, c.y))
	var half := area_size / 2.0
	var x0 := -half + c.x * chunk_size
	var z0 := -half + c.y * chunk_size
	var bufs := []
	for s in SHAPES:
		bufs.append([])
	for k in int(density * chunk_size * chunk_size):
		var x := x0 + rng.randf() * chunk_size
		var z := z0 + rng.randf() * chunk_size
		var m := _sample(x, z)
		# (The far layer is relatively thicker where the grass is thin, so
		# thin forest grass still shows far off.)
		if rng.randf() >= (sqrt(m.x) if far_layer else m.x):
			continue
		var holed := false
		for hole in _holes:
			if Vector2(x - hole.x, z - hole.y).length() < hole.z:
				holed = true
		if holed:
			continue
		var h := lerpf(min_height, max_height, m.y) * rng.randf_range(0.75, 1.2)
		var short := h < 0.5
		var shape := (3 + rng.randi() % 2) if short else rng.randi() % 3
		var size := h / (0.55 if short else 1.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size * rng.randf_range(0.85, 1.25), size, size * rng.randf_range(0.85, 1.25)))
		var y := 0.0
		if height_source:
			y = height_source.call("height", _origin.x + x, _origin.z + z)
		elif follow_terrain:
			y = Terrain.height(_origin.x + x, _origin.z + z)
		var tint := Color(1, 1, 1).lerp(Color(1.12, 1.08, 0.8), rng.randf() * 0.5).lerp(Color(0.8, 0.9, 0.8), rng.randf() * 0.3)
		# MultiMesh buffer layout: 3x4 transform rows, then the colour.
		(bufs[shape] as Array).append_array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, y,
			b.x.z, b.y.z, b.z.z, z, tint.r, tint.g, tint.b, 1.0])
	var out := []
	for b in bufs:
		out.append(PackedFloat32Array(b))
	return out


## The chunk's nodes from its buffers (on the main thread).
func _make_chunk(c: Vector2i, bufs: Array) -> Array:
	var made := []
	for i in mini(bufs.size(), SHAPES.size()):
		var buf: PackedFloat32Array = bufs[i]
		if buf.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[i]
		mm.instance_count = buf.size() / 16
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Chunk%d_%d_%d" % [c.x, c.y, i]
		mmi.multimesh = mm
		mmi.material_override = material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 1.5
		mmi.visibility_range_end = view_distance + chunk_size * 0.75
		mmi.visibility_range_end_margin = 4.0
		add_child(mmi)
		made.append(mmi)
	return made


## Bilinear lookup in the density map at a local ground point:
## (thickness, height), 0..1.
func _sample(x: float, z: float) -> Vector2:
	var u := (x / area_size + 0.5) * _map_w - 0.5
	var v := (z / area_size + 0.5) * _map_h - 0.5
	var x0 := clampi(int(floor(u)), 0, _map_w - 1)
	var y0 := clampi(int(floor(v)), 0, _map_h - 1)
	var x1 := mini(x0 + 1, _map_w - 1)
	var y1 := mini(y0 + 1, _map_h - 1)
	var fx := clampf(u - floor(u), 0.0, 1.0)
	var fy := clampf(v - floor(v), 0.0, 1.0)
	var top := _px(x0, y0).lerp(_px(x1, y0), fx)
	var bottom := _px(x0, y1).lerp(_px(x1, y1), fx)
	return top.lerp(bottom, fy)


func _px(x: int, y: int) -> Vector2:
	var i := (y * _map_w + x) * 3
	return Vector2(_map[i] / 255.0, _map[i + 1] / 255.0)


func _exit_tree() -> void:
	if _job_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_job_task)
		_job_task = -1


func _process(_delta: float) -> void:
	_stream(1)
	if not _player or not is_instance_valid(_player):
		var scene := get_tree().current_scene
		_player = scene.get_node_or_null("Player") if scene else null
		if not _player:
			return
	material.set_shader_parameter("player_pos", _player.global_position + Vector3(0, -1.0, 0))
