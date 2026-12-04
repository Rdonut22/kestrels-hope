extends Node3D

## The battery tower in the middle of the greenhouse, hollowed out
## (world/greenhouse.gd makes this node): a tall eight-sided room inside its
## shell from the greenhouse floor up to about 21 m, empty for now (a
## staircase and a control room are to come), entered by a doorway on the
## side facing the foot of the greenhouse stairs.
##
## The tower itself (tools/build_scenes.gd _greenhouse_battery) is the Great
## Ring's kit tower, scaled: a closed shell. Here, at run time:
##   - the room: walls, ceiling and floor facing in, in the tower's own
##     panels (its textures laid on in world space), with glowing strips up
##     the corners;
##   - the doorway: cut out of the shell (its material, with the doorway
##     box discarded), lined with a short passage through the wall;
##   - collision: the shell's own triangles outside, except round the
##     doorway, where walls of boxes leave the opening; the room's walls
##     inside; and a floor.
##
## Coordinates: this node's frame is the tower's, unscaled: origin on the
## tower's axis at the greenhouse floor, +X and +Z the tower's own axes
## (the doorway is on its -Z side).

## The room (metres): half its length (X) and width (Z), the corners cut
## off, and how tall. Measured to fit inside the shell at every height.
@export var half_x := 3.6
@export var half_z := 3.2
@export var chamfer := 1.2
@export var height := 20.5
## The doorway: width, height, and how far out through the shell it goes.
@export var door_width := 2.6
@export var door_height := 3.6
@export var door_reach := 6.7

var tower: MeshInstance3D
var tower_body: StaticBody3D
var floor_y := 0.0

## The shell's weathered material (world/greenhouse_tower_shell.gdshader);
## world/greenhouse.gd sets its daytime glow ("fill").
var shell_material: ShaderMaterial
var _panel: StandardMaterial3D
var _glow: StandardMaterial3D


func _ready() -> void:
	if tower == null:
		return
	top_level = true
	var b := tower.global_basis.orthonormalized()
	global_transform = Transform3D(b, Vector3(tower.global_position.x, floor_y, tower.global_position.z))
	_make_materials()
	_build_room()
	_cut_doorway()
	_build_collision()


func _make_materials() -> void:
	var src := tower.material_override as StandardMaterial3D
	_panel = (src.duplicate() as StandardMaterial3D) if src else StandardMaterial3D.new()
	_panel.uv1_triplanar = true
	_panel.uv1_world_triplanar = true
	_panel.uv1_scale = Vector3.ONE * 0.12
	_panel.albedo_color = Color(0.55, 0.6, 0.66)
	_panel.emission_energy_multiplier = 1.5
	_panel.disable_fog = false
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.albedo_color = Color(0.45, 0.85, 1.0)


## The room's outline (corners, anticlockwise seen from above).
func _outline() -> PackedVector2Array:
	var x := half_x
	var z := half_z
	var c := chamfer
	return PackedVector2Array([Vector2(x - c, -z), Vector2(x, -z + c), Vector2(x, z - c), Vector2(x - c, z),
		Vector2(-x + c, z), Vector2(-x, z - c), Vector2(-x, -z + c), Vector2(-x + c, -z)])


func _build_room() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var o := _outline()
	var n := o.size()
	var dw := door_width * 0.5
	for i in n:
		var a := o[(i + 1) % n]
		var b := o[i]
		# The -Z wall (from the last corner round to the first) has the doorway.
		if is_equal_approx(a.y, -half_z) and is_equal_approx(b.y, -half_z):
			# (a is on the +X side, b on the -X side.)
			_wall(st, a, Vector2(dw, a.y), 0.0, height)
			_wall(st, Vector2(-dw, a.y), b, 0.0, height)
			_wall(st, Vector2(dw, a.y), Vector2(-dw, a.y), door_height, height)
		else:
			_wall(st, a, b, 0.0, height)
	# Ceiling and floor.
	for i in range(1, n - 1):
		_tri(st, Vector3(o[0].x, height, o[0].y), Vector3(o[i].x, height, o[i].y), Vector3(o[i + 1].x, height, o[i + 1].y))
		_tri(st, Vector3(o[0].x, 0.02, o[0].y), Vector3(o[i + 1].x, 0.02, o[i + 1].y), Vector3(o[i].x, 0.02, o[i].y))
	# The passage out through the wall: its sides, its top and its floor.
	var z0 := -half_z
	var z1 := -door_reach
	_quad(st, Vector3(-dw, 0, z1), Vector3(-dw, 0, z0), Vector3(-dw, door_height, z0), Vector3(-dw, door_height, z1))
	_quad(st, Vector3(dw, 0, z0), Vector3(dw, 0, z1), Vector3(dw, door_height, z1), Vector3(dw, door_height, z0))
	_quad(st, Vector3(-dw, door_height, z0), Vector3(dw, door_height, z0), Vector3(dw, door_height, z1), Vector3(-dw, door_height, z1))
	_quad(st, Vector3(-dw, 0.02, z1), Vector3(dw, 0.02, z1), Vector3(dw, 0.02, z0), Vector3(-dw, 0.02, z0))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Room"
	mi.mesh = st.commit()
	mi.material_override = _panel
	add_child(mi)
	# Glowing strips up the room's corners and round the doorway.
	var strips := SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var p := o[i]
		var inward := -Vector2(p.x, p.y).normalized() * 0.03
		var q := p + inward
		var side := Vector2(-p.y, p.x).normalized() * 0.06
		_quad(strips, Vector3(q.x - side.x, 0.3, q.y - side.y), Vector3(q.x + side.x, 0.3, q.y + side.y),
			Vector3(q.x + side.x, height - 0.3, q.y + side.y), Vector3(q.x - side.x, height - 0.3, q.y - side.y))
	var fz := -half_z + 0.03
	for x in [-dw - 0.12, dw + 0.04]:
		_quad(strips, Vector3(x, 0, fz), Vector3(x + 0.08, 0, fz), Vector3(x + 0.08, door_height + 0.1, fz), Vector3(x, door_height + 0.1, fz))
	_quad(strips, Vector3(-dw - 0.12, door_height + 0.04, fz), Vector3(dw + 0.12, door_height + 0.04, fz), Vector3(dw + 0.12, door_height + 0.12, fz), Vector3(-dw - 0.12, door_height + 0.12, fz))
	var sm := MeshInstance3D.new()
	sm.name = "Strips"
	sm.mesh = strips.commit()
	sm.material_override = _glow
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sm)


## A wall from a to b (plan points), bottom to top, facing into the room.
func _wall(st: SurfaceTool, a: Vector2, b: Vector2, bottom: float, top: float) -> void:
	_quad(st, Vector3(b.x, bottom, b.y), Vector3(a.x, bottom, a.y), Vector3(a.x, top, a.y), Vector3(b.x, top, b.y))


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Front faces wind clockwise as seen.
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


## The shell's material (world/greenhouse_tower_shell.gdshader: the same
## textures), with the doorway's box left out, so the passage shows through.
func _cut_doorway() -> void:
	var src := tower.material_override as BaseMaterial3D
	if src == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/greenhouse_tower_shell.gdshader")
	mat.set_shader_parameter("albedo_tex", src.albedo_texture)
	mat.set_shader_parameter("metallic_tex", src.metallic_texture)
	mat.set_shader_parameter("roughness_tex", src.roughness_texture)
	mat.set_shader_parameter("emission_tex", src.emission_texture)
	mat.set_shader_parameter("normal_tex", src.normal_texture)
	mat.set_shader_parameter("metallic", src.metallic)
	mat.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
	# The doorway's box, in this node's frame: across the doorway, up, and
	# out through the shell from the room's wall.
	var dz := (half_z + door_reach) * 0.5
	var box := global_transform * Transform3D(Basis(), Vector3(0, door_height * 0.5, -dz))
	mat.set_shader_parameter("door_space", Projection(box.affine_inverse()))
	mat.set_shader_parameter("door_half", Vector3(door_width * 0.5, door_height * 0.5, (door_reach - half_z) * 0.5 + 0.05))
	mat.set_shader_parameter("moss_tex", load("res://world/models/greenhouse/moss_albedo.jpg"))
	mat.set_shader_parameter("base_y", floor_y)
	tower.material_override = mat
	shell_material = mat


func _build_collision() -> void:
	var shell := StaticBody3D.new()
	shell.name = "TowerShell"
	shell.top_level = true
	add_child(shell)
	shell.global_transform = Transform3D.IDENTITY
	# The shell's own triangles (in the world), but none that reach into
	# the doorway.
	var to_world := tower.global_transform
	var to_room := global_transform.affine_inverse()
	var faces := tower.mesh.get_faces()
	var keep := PackedVector3Array()
	var dw := door_width * 0.5
	var near_door := AABB(Vector3(-dw - 0.3, -1.0, -door_reach - 1.0), Vector3(door_width + 0.6, door_height + 1.3, door_reach - half_z + 1.3))
	for i in range(0, faces.size(), 3):
		var tri := PackedVector3Array([to_world * faces[i], to_world * faces[i + 1], to_world * faces[i + 2]])
		var bb := AABB(to_room * tri[0], Vector3.ZERO)
		bb = bb.expand(to_room * tri[1]).expand(to_room * tri[2])
		if bb.intersects(near_door):
			continue
		keep.append_array(tri)
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(keep)
	cs.shape = shape
	shell.add_child(cs)
	# Round the doorway, where the shell's triangles were left out: jambs
	# either side and a lintel over it, through the wall.
	var depth := door_reach - half_z
	var zc := -half_z - depth * 0.5
	var wide := half_x + 1.0
	var tall := door_height + 4.0
	_box(Vector3((-wide - dw) * 0.5, tall * 0.5, zc), Vector3(wide - dw, tall, depth))
	_box(Vector3((wide + dw) * 0.5, tall * 0.5, zc), Vector3(wide - dw, tall, depth))
	_box(Vector3(0, door_height + 2.0, zc), Vector3(door_width, 4.0, depth))
	# Inside: the room's walls and ceiling, and a floor under it all.
	var inner := PackedVector3Array()
	var o := _outline()
	for i in o.size():
		var a := o[i]
		var b := o[(i + 1) % o.size()]
		var p0 := global_transform * Vector3(a.x, 0, a.y)
		var p1 := global_transform * Vector3(b.x, 0, b.y)
		var up := Vector3.UP * height
		if is_equal_approx(a.y, -half_z) and is_equal_approx(b.y, -half_z):
			continue   # the doorway's wall: the boxes above
		inner.append_array([p0, p1, p1 + up, p0, p1 + up, p0 + up])
	var ics := CollisionShape3D.new()
	var ishape := ConcavePolygonShape3D.new()
	ishape.backface_collision = true
	ishape.set_faces(inner)
	ics.shape = ishape
	shell.add_child(ics)
	_box(Vector3(0, -0.25, -0.5), Vector3(half_x * 2.0 + 1.0, 0.5, half_z * 2.0 + 3.0))
	# The tower's old collision, a solid box round it all, goes.
	if tower_body:
		for c in tower_body.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = true


func _box(centre: Vector3, size: Vector3) -> void:
	var body := get_node("TowerShell") as StaticBody3D
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.transform = global_transform * Transform3D(Basis(), centre)
	body.add_child(cs)
