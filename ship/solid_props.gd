extends Node3D

## Collision for the ship's furniture and fittings that had none, so Gana
## can't walk through them (the user: nothing solid is walk-through except
## plants). Added by tools/build_scenes.gd to the ship (both versions) as a
## child of ShipInterior; `targets` are paths from there.
##
## Once the ship has built itself (its builders run in _ready or deferred),
## each target's meshes get a matching shape on one StaticBody3D here:
## "convex" wraps each piece (couch cushions, panels, the locker door),
## "trimesh" follows its surface exactly (long hoses along the walls, which a
## wrapper would stretch across the corridor). The meshes the static batcher
## has joined are still read (it keeps them in the "batched_mesh" meta).

## [path from ShipInterior, "convex" or "trimesh"]
@export var targets: Array = [
	["Lounge/Couch", "convex"],
	["LockerDoor", "convex"],
	["KestrelExterior/CockpitFitout/LeftWall/Section", "convex"],
	["KestrelExterior/CockpitFitout/RightWall/Section", "convex"],
	["KestrelExterior/CockpitFitout/LeftWall/Locker", "convex"],
	["KestrelExterior/CockpitFitout/LeftWall/Satchel", "convex"],
	["KestrelExterior/CockpitFitout/Dashboard", "convex"],
	["FlexHoses", "trimesh"],
	["DistributionBoard/PowerCables", "trimesh"],
	["CorridorDressing/Hatch", "convex"],
	["PartsBarrel", "convex"],
]
## Frames to wait for the builders.
@export var wait_frames := 3

var _shapes := {}   # mesh -> shape (each mesh's shape made once)


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for i in wait_frames:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var root := get_parent() as Node3D
	var body := StaticBody3D.new()
	body.name = "Solids"
	add_child(body)
	body.global_transform = root.global_transform
	var inv := root.global_transform.affine_inverse()
	for t: Array in targets:
		var n := root.get_node_or_null(NodePath(t[0])) as Node3D
		if n == null:
			continue
		var meshes: Array = n.find_children("*", "MeshInstance3D", true, false)
		if n is MeshInstance3D:
			meshes.append(n)
		for mi: MeshInstance3D in meshes:
			var mesh: Mesh = mi.mesh if mi.mesh else mi.get_meta("batched_mesh", null)
			if mesh == null:
				continue
			var shape := _shape(mesh, t[1])
			if shape == null:
				continue
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = inv * mi.global_transform
			body.add_child(cs)


func _shape(mesh: Mesh, mode: String) -> Shape3D:
	var key := [mesh, mode]
	if not _shapes.has(key):
		_shapes[key] = mesh.create_trimesh_shape() if mode == "trimesh" else _convex(mesh)
	return _shapes[key]


## Simplifying a wrapper takes ~30 ms a piece (seconds, for the couch), so
## only those with too many corners for the physics are simplified.
const MAX_CORNERS := 128


func _convex(mesh: Mesh) -> Shape3D:
	var shape := mesh.create_convex_shape(true, false)
	if shape and shape.points.size() > MAX_CORNERS:
		return mesh.create_convex_shape(true, true)
	return shape
