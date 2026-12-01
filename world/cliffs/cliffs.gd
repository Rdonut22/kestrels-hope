@tool
class_name SeaCliffs
extends Node3D

## The sea cliffs north of the east forest and the ocean below them: the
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

const Line := preload("res://world/cliffs/cliff_line.gd")
const Terrain := preload("res://world/east_terrain.gd")
const ROCK_HI := "res://world/cliffs/models/cliff_rock_hi.glb"
const ROCK := "res://world/cliffs/models/cliff_rock.glb"
const ROCK_FAR := "res://world/cliffs/models/cliff_rock_far.glb"
const OCEAN_SHADER := preload("res://world/cliffs/ocean.gdshader")

## The rock model's half-size (model units): across, up, deep.
const HALF := Vector3(0.95, 0.8, 0.66)

## Each rock's size (model units to metres), and how far apart they sit.
@export var rock_scale := 18.0
@export var spacing := 23.0
## How far each tier steps down and out to sea below the one above.
@export var tier_drop := 25.0
@export var tier_out := 6.0
@export var tiers := 4
@export var stretch := 120.0
## Detail distances: detailed rock within near_range, middle to mid_range.
@export var near_range := 60.0
@export var mid_range := 160.0
@export var far_range := 1800.0
## The barrier: how far back from the edge, and from x to x.
@export var barrier_back := 2.5
@export var barrier_from := 95.0
@export var barrier_to := 925.0
@export var seed := 9077

var _ocean_mat: ShaderMaterial
var _t := 0.0


func _ready() -> void:
	var meshes := [_first_mesh(ROCK_HI), _first_mesh(ROCK), _first_mesh(ROCK_FAR)]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var x := Line.X0
	while x < Line.X1:
		var x1 := minf(x + stretch, Line.X1)
		var rocks: Array = []   # per tier: [Transform3D]
		for t in tiers:
			rocks.append([])
		var rx := x + spacing * 0.5
		while rx < x1:
			for t in tiers:
				(rocks[t] as Array).append(_rock(rx + rng.randf_range(-4.0, 4.0) + (spacing * 0.5 if t % 2 else 0.0), t, rng))
			rx += spacing * rng.randf_range(0.85, 1.1)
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
	if not Engine.is_editor_hint():
		add_child(_barrier())


func _process(delta: float) -> void:
	# The ocean's haze follows the time of day's fog colour.
	_t += delta
	if _t < 0.5 or _ocean_mat == null:
		return
	_t = 0.0
	var w := get_world_3d()
	var env := w.environment if w else null
	if env:
		_ocean_mat.set_shader_parameter("haze", env.fog_light_color)


## One rock: tier `t` (0 at the top) at about x, its rough face out to sea.
func _rock(x: float, t: int, rng: RandomNumberGenerator) -> Transform3D:
	var edge := Line.edge_z(x)
	var top := Terrain.height(x, edge + 1.5) if x >= 100.0 else 0.0
	var s := rock_scale * rng.randf_range(0.88, 1.15)
	var sy := s * rng.randf_range(0.95, 1.2)
	var yaw := PI + rng.randf_range(-0.3, 0.3)
	if rng.randf() < 0.25:
		yaw += rng.randf_range(-0.5, 0.5)
	var b := Basis(Vector3.UP, yaw).scaled_local(Vector3(s, sy, s))
	# The top tier's mossy top a little above the ground at the edge; its
	# face just past the edge.
	var y := top + 0.3 - HALF.y * sy - t * tier_drop + rng.randf_range(-1.5, 1.0)
	var z := edge + HALF.z * s - 2.0 - t * tier_out - rng.randf_range(0.0, 3.0)
	return Transform3D(b, Vector3(x, y, z))


func _multimesh(n: String, mesh: Mesh, xfs: Array, from: float, to: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.visibility_range_begin_margin = 5.0 if from > 0.0 else 0.0
	mi.visibility_range_end_margin = 5.0
	return mi


## The sea: one big plane at sea level, out to the horizon.
func _ocean() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(9000.0, 5000.0)
	var mi := MeshInstance3D.new()
	mi.name = "Ocean"
	mi.mesh = plane
	mi.position = Vector3(400.0, Line.SEA, -234.0 - 2500.0 + 60.0)
	_ocean_mat = ShaderMaterial.new()
	_ocean_mat.shader = OCEAN_SHADER
	mi.material_override = _ocean_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Drawn however far its middle is (it's one big plane).
	mi.extra_cull_margin = 4000.0
	return mi


## Walls just back from the edge, following it.
func _barrier() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "EdgeBarrier"
	var x := barrier_from
	const SEG := 12.0
	while x < barrier_to:
		var xa := x
		var xb := minf(x + SEG, barrier_to)
		var a := Vector2(xa, Line.edge_z(xa) + barrier_back)
		var b := Vector2(xb, Line.edge_z(xb) + barrier_back)
		var mid := (a + b) * 0.5
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(a.distance_to(b) + 1.0, 40.0, 1.0)
		cs.shape = box
		var h := Terrain.height(mid.x, mid.y)
		cs.transform = Transform3D(Basis(Vector3.UP, -atan2(b.y - a.y, b.x - a.x)), Vector3(mid.x, h + 15.0, mid.y))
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
