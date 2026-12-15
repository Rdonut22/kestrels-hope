extends SceneTree

## Cuts the throttle (the left lever) out of the user's center console model
## and saves the two halves next to it, so the cockpit can swing the lever:
##   ship/models/center_console/console_body.res      the console without it
##   ship/models/center_console/console_throttle.res  the throttle alone
## Both in the model's own units and axes, without materials (the cockpit
## gives them the model's own material). Which triangles are the throttle:
## CockpitFitout.split_throttle (THROTTLE_* constants). Each half keeps only
## the vertices it uses.
##
## Done once, headless, because the imported mesh is stored compressed and
## reading it back at run time isn't reliable under the real renderer:
##   godot --headless --path . --script tools/split_console.gd
## Run it again if the console model or the THROTTLE_* constants change.

const DIR := "res://ship/models/center_console/"


func _initialize() -> void:
	var scene: Node = (load(CockpitFitout.CONSOLE_PATH) as PackedScene).instantiate()
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var parts := CockpitFitout.split_throttle(mi.mesh)
	if parts.size() != 2:
		push_error("split_console: couldn't split the console mesh")
		quit(1)
		return
	var fails := 0
	for pair in [[parts[0], "console_body.res"], [parts[1], "console_throttle.res"]]:
		var compact := _compact(pair[0] as ArrayMesh)
		var err := ResourceSaver.save(compact, DIR + String(pair[1]), ResourceSaver.FLAG_COMPRESS)
		print("%s: %d triangles, %d vertices, %s" % [pair[1], compact.surface_get_array_index_len(0) / 3,
			compact.surface_get_array_len(0), "saved" if err == OK else "error %d" % err])
		if err != OK:
			fails += 1
	scene.free()
	quit(1 if fails else 0)


## A copy of `mesh` holding only the vertices its triangles use, with no
## material.
func _compact(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var remap := {}
	var order := PackedInt32Array()
	var new_idx := PackedInt32Array()
	new_idx.resize(idx.size())
	for i in idx.size():
		var v := idx[i]
		if not remap.has(v):
			remap[v] = order.size()
			order.append(v)
		new_idx[i] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		var src: Variant = arrays[a]
		if src == null or a == Mesh.ARRAY_INDEX:
			continue
		var per := _per_vertex(a)
		var dst: Variant = _empty_like(src)
		for v in order:
			for k in per:
				dst.append(src[v * per + k])
		out[a] = dst
	out[Mesh.ARRAY_INDEX] = new_idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return am


func _per_vertex(a: int) -> int:
	match a:
		Mesh.ARRAY_TANGENT, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS:
			return 4
	return 1


func _empty_like(src: Variant) -> Variant:
	match typeof(src):
		TYPE_PACKED_VECTOR3_ARRAY:
			return PackedVector3Array()
		TYPE_PACKED_VECTOR2_ARRAY:
			return PackedVector2Array()
		TYPE_PACKED_FLOAT32_ARRAY:
			return PackedFloat32Array()
		TYPE_PACKED_COLOR_ARRAY:
			return PackedColorArray()
		TYPE_PACKED_INT32_ARRAY:
			return PackedInt32Array()
		TYPE_PACKED_BYTE_ARRAY:
			return PackedByteArray()
	return []
