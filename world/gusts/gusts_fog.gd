extends Node3D

## The Gusts' fog: soft painted banks of mist drifting slowly down the
## hills towards the sea, and spilling over the cliffs where they fade.
## (world/gusts/gusts.gd makes this node.)
##
## Each wisp is a bank of 1 to 6 puffs (world/gusts/gusts_fog.gdshader)
## strung out along the slope's contour, each puff sitting at the ground's
## own height so the bank drapes over the hills. Wisps differ a lot: long
## low ribbons, tall billowing banks, small stray puffs. They gather in the
## hollows, drift downhill (world/gusts/gusts_terrain.gd's downhill()) at
## their own slow pace, wander a little across the slope, rise and sink,
## fade in where they're born on the upper slopes, and fade out once they
## have drifted over the cliff edge or grown old.
##
## All puffs are one MultiMesh, rewritten each frame far-to-near from the
## camera so the see-through puffs overlap in the right order.
##
## Coordinates: the crash site's, like gusts.gd (this node sits at its
## ground height).

const Land := preload("res://world/gusts/gusts_terrain.gd")
const SHADER := preload("res://world/gusts/gusts_fog.gdshader")

@export var wisp_count := 58
## Drift speed range (metres a second).
@export var speed := Vector2(0.35, 1.25)
@export var seed := 2611
## Fade in and out (seconds).
@export var fade_time := 14.0

const MAX_PUFFS := 6

var _rng := RandomNumberGenerator.new()
var _mm: MultiMesh
var _mat: ShaderMaterial
## Each wisp: Dictionary (see _spawn).
var _wisps: Array[Dictionary] = []
var _sun: DirectionalLight3D


func _ready() -> void:
	_rng.seed = seed
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = wisp_count * MAX_PUFFS
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Puffs"
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The puffs move about the whole area: never cull the lot.
	mmi.extra_cull_margin = 2000.0
	add_child(mmi)
	for i in wisp_count:
		var w := _spawn(true)
		_wisps.append(w)
	_update(0.0)


## A new wisp. At the start they're spread over the whole area, part way
## through their lives; later ones are born on the upper slopes.
func _spawn(anywhere: bool) -> Dictionary:
	var p := Vector2.ZERO
	for attempt in 40:
		var z := _rng.randf_range(Land.HILLS_Z0 + 40.0, Land.Z1 - 20.0)
		var x: float
		if anywhere:
			x = _rng.randf_range(Land.edge_x(z) - 10.0, Land.X1 - 20.0)
		else:
			# Upper slopes: the northern half and the high east.
			x = _rng.randf_range(lerpf(Land.edge_x(z), Land.X1, 0.45), Land.X1 - 15.0)
		p = Vector2(x, z)
		# Prefer hollows: compare with the ground around.
		var here := Land.height(x, z)
		var around := (Land.height(x + 25.0, z) + Land.height(x - 25.0, z) + Land.height(x, z + 25.0) + Land.height(x, z - 25.0)) * 0.25
		if here < around + 1.0 or _rng.randf() < 0.3:
			break
	# Size: mostly modest, a few very long ribbons, a few tiny strays.
	var r := _rng.randf()
	var length: float
	var thick: float
	if r < 0.2:
		# Small stray puffs.
		length = _rng.randf_range(5.0, 12.0)
		thick = _rng.randf_range(3.0, 6.0)
	elif r < 0.55:
		# Low ribbons, long and thin.
		length = _rng.randf_range(30.0, 90.0)
		thick = _rng.randf_range(3.0, 6.0)
	elif r < 0.8:
		# Billowing banks.
		length = _rng.randf_range(18.0, 45.0)
		thick = _rng.randf_range(7.0, 14.0)
	else:
		# The odd big one rolling over a ridge.
		length = _rng.randf_range(50.0, 110.0)
		thick = _rng.randf_range(10.0, 18.0)
	var n := clampi(int(ceil(length / (thick * 1.8))), 1, MAX_PUFFS)
	var puffs := []
	for k in n:
		var along := 0.0 if n == 1 else lerpf(-0.5, 0.5, float(k) / float(n - 1)) * length
		var w := length / n * _rng.randf_range(1.4, 2.1)
		var h := thick * _rng.randf_range(0.6, 1.25)
		puffs.append({
			"along": along + _rng.randf_range(-0.15, 0.15) * w,
			"w": w, "h": h,
			"lift": _rng.randf_range(-0.8, 0.8),
			"seed": _rng.randf() * 100.0,
			"billow": _rng.randf(),
			"lean": _rng.randf_range(-1.0, 1.0),
		})
	var life := _rng.randf_range(160.0, 420.0)
	return {
		"pos": p,
		"dir": Land.downhill(p.x, p.y),
		"speed": _rng.randf_range(speed.x, speed.y),
		"wander": _rng.randf() * TAU,
		"hover": _rng.randf_range(0.8, 5.5),
		"bob": _rng.randf() * TAU,
		"age": _rng.randf_range(0.0, life * 0.8) if anywhere else 0.0,
		"life": life,
		"opacity": _rng.randf_range(0.45, 1.0),
		"over": 0.0,
		"puffs": puffs,
	}


## Beyond this distance from the hills the wisps can't be seen through the
## haze: they keep drifting (a cheap step every few frames) but aren't drawn.
const HIDE_BEYOND := 150.0
## Nearer than this they're placed every frame; between, every other frame.
const FULL_RATE_WITHIN := 50.0

var _acc := 0.0
var _tick := 0


func _process(delta: float) -> void:
	_acc += delta
	_tick += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var d := _distance_to_hills(cam.global_position) if cam else 0.0
	if d > HIDE_BEYOND:
		if _tick % 8 == 0:
			_update(_acc, false)
			_acc = 0.0
		return
	if d > FULL_RATE_WITHIN and _tick % 2 == 1:
		return
	_update(_acc)
	_acc = 0.0


## How far a point is from the foggy hills (0 inside them).
func _distance_to_hills(p: Vector3) -> float:
	var dx := maxf(maxf(Land.X0 - p.x, p.x - Land.X1), 0.0)
	var dz := maxf(maxf(Land.HILLS_Z0 - p.z, p.z - Land.Z1), 0.0)
	return Vector2(dx, dz).length()


## Moves the wisps on by `delta`; with `draw` false only their drift (no
## puffs placed, nothing drawn).
func _update(delta: float, draw := true) -> void:
	if _sun == null or not is_instance_valid(_sun):
		_sun = _find_sun(get_tree().current_scene if get_tree() else null)
	if _sun:
		# Mist stays near white in daylight: only a hint of the sun's colour,
		# but it dims and cools with the light towards night.
		var e := clampf(_sun.light_energy, 0.0, 1.4)
		var c := Color.WHITE.lerp(_sun.light_color, 0.25) * (0.3 + 0.62 * minf(e, 1.1))
		_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam else Vector3(0.0, 40.0, 0.0)
	var drawn := []  # [distance, Transform3D, Color]
	for i in _wisps.size():
		var w: Dictionary = _wisps[i]
		w["age"] = float(w["age"]) + delta
		w["wander"] = float(w["wander"]) + delta * 0.05
		w["bob"] = float(w["bob"]) + delta * 0.07
		var p: Vector2 = w["pos"]
		var edge := Land.edge_x(p.y)
		var over := p.x < edge
		var dir: Vector2
		if over:
			# Past the edge: carry on out to sea.
			dir = w["dir"]
			w["over"] = float(w["over"]) + delta
		else:
			var down := Land.downhill(p.x, p.y)
			var drift := down.rotated(sin(float(w["wander"])) * 0.6)
			dir = (w["dir"] as Vector2).lerp(drift, clampf(delta * 0.2, 0.0, 1.0)).normalized()
		w["dir"] = dir
		p += dir * float(w["speed"]) * delta
		w["pos"] = p
		# Fade in at birth, out with age or once well out over the sea.
		var fade := smoothstep(0.0, fade_time, float(w["age"]))
		fade *= 1.0 - smoothstep(float(w["life"]) - fade_time * 2.0, float(w["life"]), float(w["age"]))
		fade *= 1.0 - smoothstep(10.0, 45.0, float(w["over"]) * float(w["speed"]))
		# The fog stays on the hills: it thins out as it nears the crash
		# site (downhill, west, at the hills' foot).
		fade *= smoothstep(Land.HILLS_Z0, Land.HILLS_Z0 + 35.0, p.y)
		var gone := float(w["age"]) > float(w["life"]) or float(w["over"]) * float(w["speed"]) > 45.0 \
			or p.x > Land.X1 + 10.0 or p.y < Land.HILLS_Z0 or p.y > Land.Z1
		if gone:
			_wisps[i] = _spawn(false)
			continue
		if not draw:
			continue
		var across := Vector2(-dir.y, dir.x)
		var hover := float(w["hover"]) + sin(float(w["bob"])) * 1.2
		for puff in w["puffs"]:
			var at: Vector2 = p + across * float(puff["along"])
			var ground := _ground(at)
			# The quad faces the camera: lift it to the higher of its two
			# ends' ground, so it never cuts into the slope beside it.
			var side := Vector2(eye.z - at.y, -(eye.x - at.x))
			if side.length() > 0.01:
				side = side.normalized() * float(puff["w"]) * 0.35
				ground = maxf(ground, (_ground(at + side) + _ground(at - side)) * 0.5)
			if at.x < Land.edge_x(at.y):
				# Out over the cliff: keep the height it had at the lip and
				# sink slowly down the face.
				ground = Land.lip(at.y) - float(w["over"]) * 0.4
			var base := ground + hover + float(puff["lift"]) - float(puff["h"]) * 0.18
			var origin := Vector3(at.x, base, at.y)
			var xf := Transform3D(Basis.from_scale(Vector3(float(puff["w"]), float(puff["h"]), 1.0)), origin)
			var a := fade * float(w["opacity"])
			drawn.append([eye.distance_squared_to(origin), xf,
				Color(float(puff["seed"]), a, float(puff["billow"]), float(puff["lean"]))])
	if not draw:
		_mm.visible_instance_count = 0
		return
	drawn.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	_mm.visible_instance_count = drawn.size()
	for i in drawn.size():
		_mm.set_instance_transform(i, drawn[i][1])
		_mm.set_instance_custom_data(i, drawn[i][2])


## The ground under a point (the lip's height out past the edge).
func _ground(at: Vector2) -> float:
	if at.x < Land.edge_x(at.y):
		return Land.lip(at.y)
	return Land.height(at.x, at.y)


func _find_sun(n: Node) -> DirectionalLight3D:
	if n == null:
		return null
	if n is DirectionalLight3D and (n as DirectionalLight3D).visible:
		return n
	for c in n.get_children():
		var s := _find_sun(c)
		if s:
			return s
	return null
