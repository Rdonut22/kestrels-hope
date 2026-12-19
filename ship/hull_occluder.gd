class_name HullOccluder
extends OccluderInstance3D

## Occlusion culling for the ship: an occluder made from the hull's own
## finished CSG mesh (the solid shell with every room, doorway and window
## carved out), so Godot skips whatever the walls hide (other rooms, their
## ceiling panels and fixtures, and the whole outside world while Gana is
## inside) and keeps drawing what shows through a window or a doorway.
## Nothing visible changes; a closed sliding door is a hole in the hull, so
## what's behind it is simply still drawn.
##
## Sits under the ship root; finds the sibling "Hull" CSGCombiner3D. Needs
## the project's rendering/occlusion_culling/use_occlusion_culling.
## Triangles smaller than MIN_AREA are left out: they hide next to nothing
## and only slow the culling.

const MIN_AREA := 0.01  # m²


func _ready() -> void:
	bake_simplification_distance = 0.0
	# The CSG mesh is built at the end of the frame.
	await get_tree().process_frame
	await get_tree().process_frame
	var hull := get_parent().get_node_or_null("Hull") as CSGShape3D
	if hull == null:
		return
	build(hull)


func build(hull: CSGShape3D) -> void:
	var meshes := hull.get_meshes()
	if meshes.size() < 2:
		return
	var xf: Transform3D = meshes[0]
	var mesh := meshes[1] as Mesh
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		# CSG meshes come without an index list: then every 3 vertices is a triangle.
		var ind := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			ind = arr[Mesh.ARRAY_INDEX]
		var count := ind.size() if ind.size() else v.size()
		for t in range(0, count, 3):
			var a: Vector3 = v[ind[t] if ind.size() else t]
			var b: Vector3 = v[ind[t + 1] if ind.size() else t + 1]
			var c: Vector3 = v[ind[t + 2] if ind.size() else t + 2]
			if (b - a).cross(c - a).length() * 0.5 < MIN_AREA:
				continue
			var base := verts.size()
			verts.append_array([a, b, c])
			idx.append_array([base, base + 1, base + 2])
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, idx)
	occluder = occ
	global_transform = hull.global_transform * xf
