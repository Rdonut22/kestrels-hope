class_name MekiHatch
extends Node3D

## The way into Meki. The hub on his left side is a separate piece of his
## model, held on by four hex bolts; for the repair it comes off as an access
## panel, and there's a real cavity behind it with the fuse in it.
##
## MekiHatch.fit(meki) makes one on his model: it takes the hub and its bolts
## out of his meshes (the other side's stay), opens a hole in the drum behind
## them (meki_paint.gdshader `opening`) and builds what's inside.
##
## Origin: the middle of the drum's side face; X forwards along him, Y up, +Z
## straight out of him. Metres.

## Where the hub is in the model's own units, and the scale he's shown at.
const HUB := Vector3(-0.119, 0.422, 0.184)
const S := 0.7
## His own bolts' places round the hub (measured from the model).
const NUTS: Array[Vector3] = [Vector3(-0.0546, -0.0259, 0.0210), Vector3(-0.0336, -0.0462, 0.0210),
	Vector3(-0.0042, -0.0553, 0.0210), Vector3(0.0525, -0.0280, 0.0210)]
const NUT_AF := 0.0110
const NUT_H := 0.0118
## How far a nut climbs its stud before it's free.
const THREAD := 0.0110
const HOLE := 0.0476
const DEEP := 0.088
const WALL := 0.0580
const FUSE_AT := Vector3(0.0, 0.003, -0.036)

var panel: Node3D
var nuts: Array[Node3D] = []
var fuse_old: GlassFuse
var fuse_new: GlassFuse
## The two beads that hold the new fuse in its clips, once it's been torched.
var welds: Array[MeshInstance3D] = []
var _weld_mat: StandardMaterial3D
## Outlines where something goes back: a nut on each stud, the fuse.
var ghosts := {}


static func fit(meki: Node3D) -> MekiHatch:
	var model: Node3D = meki.call("body")
	var old := model.get_node_or_null("Hatch") as MekiHatch
	if old:
		return old
	var hub := model.find_child("Sphere_004", true, false) as MeshInstance3D
	var bolts := model.find_child("Cylinder_005", true, false) as MeshInstance3D
	var drum := model.find_child("Cylinder_001", true, false) as MeshInstance3D
	if hub == null or bolts == null or drum == null:
		push_error("Meki's model has no hub, bolts or drum to open")
		return null
	var h := MekiHatch.new()
	h.name = "Hatch"
	model.add_child(h)
	var to_model := model.global_transform.affine_inverse()
	var root := hub.get_parent() as Node3D
	h.position = to_model * root.global_transform * HUB
	h._build(hub, bolts, drum, root)
	return h


func _build(hub: MeshInstance3D, bolts: MeshInstance3D, drum: MeshInstance3D, root: Node3D) -> void:
	# The model's own space, as a child of this node.
	var from_root := Transform3D(Basis.from_scale(Vector3.ONE * S), -HUB * S)
	panel = Node3D.new()
	panel.name = "Panel"
	add_child(panel)
	var mine := _split(hub, true)
	hub.mesh = _split(hub, false).mesh
	mine.name = "Hub"
	panel.add_child(mine)
	mine.transform = from_root * root.global_transform.affine_inverse() * hub.global_transform
	var kept := _split(bolts, false)
	bolts.mesh = kept.mesh
	kept.free()
	# The drum behind it opens.
	var c := drum.global_transform.affine_inverse() * root.global_transform * HUB
	for i in drum.mesh.get_surface_count():
		var m := drum.get_active_material(i) as ShaderMaterial
		if m:
			m.set_shader_parameter("opening", Vector3(c.x, c.y, (HOLE + 0.001) / S))
	_build_panel_back()
	_build_nuts()
	_build_inside()
	fuse_old = GlassFuse.new(true)
	fuse_new = GlassFuse.new(false)
	for f: GlassFuse in [fuse_old, fuse_new]:
		f.position = FUSE_AT
		add_child(f)
	fuse_new.visible = false
	_weld_mat = RepairParts.glow(Color(1.0, 0.36, 0.08), 0.0)
	_weld_mat.albedo_color = Color(0.42, 0.40, 0.37)
	_weld_mat.metallic = 0.85
	_weld_mat.roughness = 0.38
	for s: float in [1.0, -1.0]:
		var k := RepairParts.Kit.new()
		for j in 4:
			var at := weld_point(s) + Vector3(0, -0.0036 + j * 0.0024, 0.0004 * (j % 2))
			Hardware.lathe(k.on("Bead"), [Vector2(0, 0.0015), Vector2(0.0011, 0.0013), Vector2(0.0019, 0.0006), Vector2(0.0022, -0.0008)], 10, Transform3D(Basis.IDENTITY, at))
		var mi := k.commit(self, "Weld", {"Bead": _weld_mat})
		mi.visible = false
		welds.append(mi)
	var g := GlassFuse.new(false)
	g.name = "FuseGhost"
	g.position = FUSE_AT
	add_child(g)
	ghosts["fuse"] = _ghost(g)


## A mesh instance with only this part's triangles on one side of him:
## `left` the hatch's (+Z), else the rest. Materials as they were.
static func _split(from: MeshInstance3D, left: bool) -> MeshInstance3D:
	var out := ArrayMesh.new()
	var node := MeshInstance3D.new()
	var up := from.position.z   # the part's own offset along his width
	for s in from.mesh.get_surface_count():
		var a: Array = from.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var at := {}
		var order := PackedInt32Array()
		var new_idx := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var z := v[idx[t]].z + v[idx[t + 1]].z + v[idx[t + 2]].z + up * 3.0
			if (z > 0.0) != left:
				continue
			for k in 3:
				var i := idx[t + k]
				if not at.has(i):
					at[i] = order.size()
					order.append(i)
				new_idx.append(at[i])
		if order.is_empty():
			continue
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_INDEX] = new_idx
		var nv := PackedVector3Array()
		var nn := PackedVector3Array()
		var nu := PackedVector2Array()
		var nt := PackedFloat32Array()
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var tan: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		for i in order:
			nv.append(v[i])
			nn.append(n[i])
			if not uv.is_empty():
				nu.append(uv[i])
			if not tan.is_empty():
				nt.append_array(tan.slice(i * 4, i * 4 + 4))
		b[Mesh.ARRAY_VERTEX] = nv
		b[Mesh.ARRAY_NORMAL] = nn
		if not nu.is_empty():
			b[Mesh.ARRAY_TEX_UV] = nu
		if not nt.is_empty():
			b[Mesh.ARRAY_TANGENT] = nt
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		out.surface_set_material(out.get_surface_count() - 1, from.get_active_material(s))
	node.mesh = out
	return node


static func materials() -> Dictionary:
	var burn := Vector3(0.002, 0.003, 0.034)
	return {
		"Skin": RepairParts.aged(Color(0.42, 0.40, 0.36), 0.5, 0.6, {"rust": 0.52, "grime": 0.2, "wear": 0.4, "fire": Vector3(0.004, 0.012, 0.045)}),
		"Lip": RepairParts.aged(Color(0.50, 0.48, 0.44), 0.8, 0.45, {"rust": 0.36, "grime": 0.12, "wear": 0.9}),
		"Steel": RepairParts.aged(Color(0.46, 0.45, 0.42), 0.7, 0.5, {"rust": 0.48, "grime": 0.16, "wear": 0.7}),
		"Zinc": RepairParts.aged(Color(0.60, 0.59, 0.55), 0.8, 0.45, {"rust": 0.36, "grime": 0.14, "wear": 0.6}),
		"Brass": RepairParts.aged(Color(0.52, 0.40, 0.21), 0.85, 0.48, {"rust": 0.42, "tone": Color(0.16, 0.20, 0.13), "grime": 0.12, "wear": 0.7}),
		"Bakelite": RepairParts.aged(Color(0.22, 0.12, 0.075), 0.0, 0.45, {"rust": 0.0, "grime": 0.14, "wear": 0.0, "fire": burn}),
		"Dark": RepairParts.aged(Color(0.02, 0.02, 0.02), 0.2, 0.8, {"rust": 0.0, "grime": 0.4}),
		"Red": RepairParts.aged(Color(0.40, 0.055, 0.035), 0.0, 0.62, {"rust": 0.0, "grime": 0.34}),
		"Ochre": RepairParts.aged(Color(0.50, 0.29, 0.07), 0.0, 0.62, {"rust": 0.0, "grime": 0.34}),
		"Grey": RepairParts.aged(Color(0.46, 0.46, 0.44), 0.0, 0.58, {"rust": 0.0, "grime": 0.24}),
		"Black": RepairParts.aged(Color(0.10, 0.095, 0.09), 0.0, 0.48, {"rust": 0.0, "grime": 0.15}),
		"Tie": RepairParts.aged(Color(0.55, 0.50, 0.40), 0.0, 0.8, {"rust": 0.0, "grime": 0.25}),
		"Can": RepairParts.aged(Color(0.20, 0.25, 0.27), 0.0, 0.45, {"painted": 1.0, "rust": 0.32, "grime": 0.14, "wear": 0.6}),
	}


## A closed back on the hub, so it's a solid thing in the hand.
func _build_panel_back() -> void:
	var k := RepairParts.Kit.new()
	Hardware.lathe(k.on("Steel"), [Vector2(HOLE - 0.0012, 0.004), Vector2(HOLE - 0.0012, 0.004), Vector2(HOLE - 0.0012, -0.003),
		Vector2(HOLE - 0.0022, -0.004), Vector2(0.0, -0.004)], 40)
	k.commit(panel, "Back", materials())


func _build_nuts() -> void:
	var zinc := Hardware.metal("zinc")
	zinc.set_shader_parameter("rust", 0.4)
	zinc.set_shader_parameter("grime", 0.6)
	var thread := Hardware.metal("satin")
	thread.set_shader_parameter("grime", 0.6)
	var hm := Hardware.Mesher.new()
	Hardware.hex_nut(hm, NUT_AF, NUT_H, 0.0034)
	var nut_mesh := hm.commit(zinc)
	var sm := Hardware.Mesher.new()
	Hardware.threaded_rod(sm, 0.0033, 0.0305, 0.0012, 0.0005, 0.0)
	var stud_mesh := sm.commit(thread)
	for i in NUTS.size():
		var stud := MeshInstance3D.new()
		stud.name = "Stud%d" % i
		stud.mesh = stud_mesh
		stud.position = Vector3(NUTS[i].x, NUTS[i].y, 0.0)
		add_child(stud)
		var n := Node3D.new()
		n.name = "Nut%d" % i
		add_child(n)
		n.position = NUTS[i]
		var mi := MeshInstance3D.new()
		mi.name = "Hex"
		mi.mesh = nut_mesh
		mi.rotation.z = i * 0.4
		n.add_child(mi)
		nuts.append(n)
		var g := MeshInstance3D.new()
		g.name = "NutGhost%d" % i
		g.mesh = nut_mesh
		g.position = NUTS[i]
		add_child(g)
		ghosts["nut%d" % i] = _ghost(g)


## An outline of something that isn't there: its own meshes draw nothing.
static func _ghost(n: Node3D) -> OutlineSet:
	var set_ := OutlineSet.new(n, 0.0026)
	var all := n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		all.append(n)
	for m: MeshInstance3D in all:
		if not m.name.begins_with("Outline"):
			m.layers = 0
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return set_


func _build_inside() -> void:
	var k := RepairParts.Kit.new()
	# The cavity: back plate, wall, and the lip it narrows to at the opening.
	Hardware.lathe(k.on("Skin"), [Vector2(0, -DEEP), Vector2(WALL * 0.5, -DEEP), Vector2(WALL - 0.006, -DEEP), Vector2(WALL, -DEEP + 0.006),
		Vector2(WALL, -DEEP + 0.03), Vector2(WALL, -DEEP + 0.03), Vector2(WALL - 0.002, -DEEP + 0.0315), Vector2(WALL - 0.002, -DEEP + 0.0345),
		Vector2(WALL, -DEEP + 0.036), Vector2(WALL, -DEEP + 0.036), Vector2(WALL, -0.0055)], 48)
	Hardware.lathe(k.on("Lip"), [Vector2(WALL, -0.0055), Vector2(HOLE, -0.0045), Vector2(HOLE, -0.0045), Vector2(HOLE, -0.0004),
		Vector2(HOLE + 0.0008, 0.0008), Vector2(HOLE + 0.0008, 0.0008), Vector2(HOLE + 0.0075, 0.0008), Vector2(HOLE + 0.0075, 0.0008), Vector2(HOLE + 0.0082, 0.0)], 56)
	# Ribs up the wall.
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var out := Vector3(cos(a), sin(a), 0)
		RepairParts.box(k.on("Steel"), Vector3.ZERO, Vector3(0.004, 0.006, 0.05), 0.0008,
			Transform3D(Basis(out, Vector3.BACK.cross(out), Vector3.BACK), out * (WALL - 0.002) + Vector3(0, 0, -0.056)))
	# The bracket the fuse holder's screwed to.
	RepairParts.box(k.on("Steel"), Vector3(0, 0.002, -0.0655), Vector3(0.098, 0.036, 0.003), 0.0008)
	for s: float in [-1.0, 1.0]:
		RepairParts.box(k.on("Steel"), Vector3(s * 0.047, 0.002, -0.0755), Vector3(0.003, 0.036, 0.022), 0.0008)
		for y: float in [-0.011, 0.015]:
			RepairParts.screw(k, Vector3(s * 0.0405, y, -0.064), 0.0032, s + y * 90.0)
	_build_holder(k)
	_build_fittings(k)
	_build_wiring(k)
	k.commit(self, "Inside", materials())


## The fuse holder: a moulded block, a round trough for the glass, and two
## sprung brass clips on their terminals.
func _build_holder(k: RepairParts.Kit) -> void:
	var f := FUSE_AT
	RepairParts.box(k.on("Bakelite"), Vector3(0, f.y, -0.0575), Vector3(0.066, 0.024, 0.013), 0.0015)
	for s: float in [-1.0, 1.0]:
		RepairParts.box(k.on("Bakelite"), Vector3(s * 0.0305, f.y, -0.047), Vector3(0.005, 0.024, 0.012), 0.001)
	# The trough: half a pipe along X, open to the front.
	var r0 := 0.0074
	var r1 := 0.0094
	var bake := k.on("Bakelite")
	var steps := 14
	var p := func(r: float, i: int, x: float) -> Vector3:
		var a := lerpf(-1.75, 1.75, float(i) / steps)
		return Vector3(x, f.y + sin(a) * r, f.z - cos(a) * r)
	for i in steps:
		var a := lerpf(-1.75, 1.75, (i + 0.5) / steps)
		var out := Vector3(0, sin(a), -cos(a))
		RoutingBoard._quad(bake, p.call(r0, i, -0.0122), p.call(r0, i + 1, -0.0122), p.call(r0, i + 1, 0.0122), p.call(r0, i, 0.0122), -out)
		RoutingBoard._quad(bake, p.call(r1, i, -0.0122), p.call(r1, i + 1, -0.0122), p.call(r1, i + 1, 0.0122), p.call(r1, i, 0.0122), out)
		for s: float in [-1.0, 1.0]:
			RoutingBoard._quad(bake, p.call(r0, i, s * 0.0122), p.call(r0, i + 1, s * 0.0122), p.call(r1, i + 1, s * 0.0122), p.call(r1, i, s * 0.0122), Vector3(s, 0, 0))
	for i: int in [0, steps]:
		RoutingBoard._quad(bake, p.call(r0, i, -0.0122), p.call(r1, i, -0.0122), p.call(r1, i, 0.0122), p.call(r0, i, 0.0122), Vector3.BACK)
	# The clips: a leaf up each side of the cap, flared at its mouth.
	var brass := k.on("Brass")
	for s: float in [-1.0, 1.0]:
		var x0 := s * 0.0185 - 0.0042
		var x1 := x0 + 0.0084
		RepairParts.box(brass, Vector3(s * 0.0205, f.y, -0.0498), Vector3(0.0125, 0.0165, 0.0014), 0.0003)
		RepairParts.box(brass, Vector3(s * 0.0185, f.y, -0.0462), Vector3(0.0084, 0.004, 0.0065), 0.0003)
		for side: float in [-1.0, 1.0]:
			var path: Array[Vector2] = []   # (y, z) round the cap
			for i in 9:
				var a := lerpf(0.1, 2.1, i / 8.0)
				path.append(Vector2(sin(a) * 0.0067 * side, -cos(a) * 0.0067))
			path.append(path[-1] + Vector2(0.0024 * side, 0.0026))
			for i in path.size() - 1:
				var q0 := path[i]
				var q1 := path[i + 1]
				var d := (q1 - q0).normalized()
				var nrm := Vector3(0, d.y * side, -d.x * side)
				var t := nrm * 0.0007
				var a0 := Vector3(x0, f.y + q0.x, f.z + q0.y)
				var a1 := Vector3(x0, f.y + q1.x, f.z + q1.y)
				var w := Vector3(x1 - x0, 0, 0)
				RoutingBoard._quad(brass, a0, a1, a1 + w, a0 + w, -nrm)
				RoutingBoard._quad(brass, a0 + t, a1 + t, a1 + t + w, a0 + t + w, nrm)
				RoutingBoard._quad(brass, a0, a1, a1 + t, a0 + t, Vector3.LEFT)
				RoutingBoard._quad(brass, a0 + w, a1 + w, a1 + t + w, a0 + t + w, Vector3.RIGHT)
				if i == path.size() - 2:
					RoutingBoard._quad(brass, a1, a1 + w, a1 + t + w, a1 + t, Vector3(0, d.x, d.y))
		# Its terminal screw, just outside the fuse's end.
		RepairParts.screw(k, Vector3(s * 0.0262, f.y - 0.0085, -0.0492), 0.0026, s * 0.8)


## A plug and socket, a terminal strip, a capacitor and its strap.
func _build_fittings(k: RepairParts.Kit) -> void:
	RepairParts.box(k.on("Black"), Vector3(-0.022, -0.033, -0.064), Vector3(0.030, 0.012, 0.018), 0.0012)
	RepairParts.box(k.on("Grey"), Vector3(-0.022, -0.033, -0.0515), Vector3(0.026, 0.009, 0.008), 0.0008)
	RepairParts.box(k.on("Black"), Vector3(-0.022, -0.0275, -0.0525), Vector3(0.007, 0.003, 0.010), 0.0006)
	for i in 4:
		RepairParts.box(k.on("Dark"), Vector3(-0.0315 + i * 0.0063, -0.033, -0.0474), Vector3(0.0038, 0.0052, 0.0006), 0.0001)
	RepairParts.box(k.on("Bakelite"), Vector3(0.022, -0.032, -0.066), Vector3(0.034, 0.015, 0.012), 0.001)
	for i in 4:
		var x := 0.0098 + i * 0.0081
		RepairParts.box(k.on("Brass"), Vector3(x, -0.032, -0.0595), Vector3(0.0062, 0.012, 0.0012), 0.0002)
		RepairParts.screw(k, Vector3(x, -0.0338, -0.0589), 0.0022, i * 1.1)
		if i < 3:
			RepairParts.box(k.on("Bakelite"), Vector3(x + 0.00405, -0.032, -0.058), Vector3(0.0011, 0.015, 0.006), 0.0002)
	RepairParts.rod(k.on("Can"), Vector3(0.006, 0.0385, -0.069), Vector3(0.034, 0.0355, -0.069), 0.0082, 20)
	RepairParts.rod(k.on("Steel"), Vector3(0.017, 0.0373, -0.069), Vector3(0.0215, 0.0368, -0.069), 0.0088, 20)
	RepairParts.rod(k.on("Dark"), Vector3(0.034, 0.0355, -0.069), Vector3(0.0355, 0.0353, -0.069), 0.0066, 20)


## Grubby bundles: the fuse's own leads, a loom over the top, the plug's tail
## and a ribbed conduit up one side; tied with waxed cord.
func _build_wiring(k: RepairParts.Kit) -> void:
	# From the clips: red to the strip, black (scorched) to the plug.
	RepairParts.wire(k.on("Red"), [Vector3(0.0262, -0.0055, -0.0475), Vector3(0.032, -0.012, -0.041), Vector3(0.033, -0.021, -0.042), Vector3(0.0285, -0.028, -0.051), Vector3(0.026, -0.0315, -0.057)], 0.0021)
	RepairParts.wire(k.on("Black"), [Vector3(-0.0262, -0.0055, -0.0475), Vector3(-0.034, -0.011, -0.040), Vector3(-0.0375, -0.020, -0.042), Vector3(-0.034, -0.028, -0.047), Vector3(-0.0285, -0.033, -0.049)], 0.0021)
	for s: float in [-1.0, 1.0]:
		RepairParts.rod(k.on("Zinc"), Vector3(s * 0.0262, -0.0075, -0.0476), Vector3(s * 0.0275, -0.0042, -0.0468), 0.0026, 10)
	# The heavy red mains: in at the lower left, over the holder and down its
	# right side, with a second one behind it.
	RepairParts.wire(k.on("Red"), [Vector3(-0.0515, -0.036, -0.050), Vector3(-0.0445, -0.021, -0.030), Vector3(-0.0405, -0.002, -0.0225), Vector3(-0.0335, 0.0145, -0.0215),
		Vector3(-0.017, 0.0215, -0.0255), Vector3(0.004, 0.0225, -0.0275), Vector3(0.024, 0.0185, -0.0245), Vector3(0.0375, 0.0055, -0.0225), Vector3(0.0425, -0.013, -0.028), Vector3(0.0475, -0.034, -0.046)], 0.0031)
	RepairParts.wire(k.on("Red"), [Vector3(-0.054, -0.022, -0.056), Vector3(-0.0455, -0.006, -0.036), Vector3(-0.0395, 0.014, -0.031), Vector3(-0.026, 0.0265, -0.0315), Vector3(-0.008, 0.034, -0.036), Vector3(0.012, 0.0405, -0.046), Vector3(0.03, 0.046, -0.058)], 0.0026)
	# The loom across the top.
	var cols := ["Ochre", "Red", "Grey", "Black", "Ochre", "Grey", "Black"]
	for i in cols.size():
		var a := TAU * i / 6.0
		var off := Vector3(0, sin(a), cos(a)) * (0.0033 if i < 6 else 0.0)
		var j := sin(i * 7.3) * 0.0016
		RepairParts.wire(k.on(cols[i]), [Vector3(-0.0565, 0.004 + j, -0.058) + off, Vector3(-0.047, 0.018, -0.047 + j) + off, Vector3(-0.030, 0.0275 + j, -0.041) + off,
			Vector3(-0.008, 0.0300, -0.043 + j) + off, Vector3(0.014, 0.0265 + j, -0.047) + off, Vector3(0.036, 0.021, -0.046) + off, Vector3(0.0565, 0.012 + j, -0.055) + off], 0.00165)
	for t: Array in [[Vector3(-0.0385, 0.0232, -0.0435), Vector2(0.86, 0.5)], [Vector3(0.0035, 0.0288, -0.0448), Vector2(0.985, -0.17)], [Vector3(0.030, 0.0228, -0.0466), Vector2(0.96, -0.27)]]:
		var d := Vector3(t[1].x, t[1].y, 0).normalized() * 0.0014
		RepairParts.rod(k.on("Tie"), t[0] - d, t[0] + d, 0.0058, 14)
	# Strays that have worked loose.
	RepairParts.wire(k.on("Grey"), [Vector3(-0.0395, 0.0205, -0.041), Vector3(-0.043, 0.009, -0.033), Vector3(-0.0435, -0.006, -0.034), Vector3(-0.040, -0.024, -0.046), Vector3(-0.0275, -0.0335, -0.049)], 0.0013)
	RepairParts.wire(k.on("Ochre"), [Vector3(0.031, 0.0205, -0.043), Vector3(0.041, 0.008, -0.034), Vector3(0.0425, -0.008, -0.036), Vector3(0.039, -0.022, -0.048), Vector3(0.0341, -0.0315, -0.057)], 0.0013)
	# The plug's tail and the strip's feeds, away round the bottom.
	for i in 4:
		RepairParts.wire(k.on(["Red", "Ochre", "Black", "Grey"][i]), [Vector3(-0.0315 + i * 0.0063, -0.034, -0.0478), Vector3(-0.030 + i * 0.0058, -0.0385, -0.0415 - i * 0.0006),
			Vector3(-0.020 + i * 0.004, -0.0445, -0.044), Vector3(-0.004 + i * 0.002, -0.0475 + i * 0.0005, -0.052 - i * 0.002), Vector3(0.014, -0.0515, -0.060 - i * 0.003)], 0.0014)
	# Conduit up the left, ribbed.
	var c := RepairParts.curve([Vector3(-0.047, -0.030, -0.074), Vector3(-0.0505, -0.012, -0.071), Vector3(-0.0505, 0.008, -0.071), Vector3(-0.044, 0.028, -0.074), Vector3(-0.031, 0.043, -0.078)], 9)
	for i in c.size() - 1:
		RepairParts.rod(k.on("Dark" if i % 2 else "Black"), c[i], c[i + 1], 0.0046 if i % 2 else 0.0054, 12)


# --------------------------------------------------------------- moving ---

## Where the torch works: the front of the clip at the fuse's right (1) or
## left (-1) end.
static func weld_point(side: float) -> Vector3:
	return FUSE_AT + Vector3(side * 0.0215, 0.0, 0.0062)


## How hot the beads look (0 cold .. 1 just run).
func set_weld_heat(heat: float) -> void:
	_weld_mat.emission_energy_multiplier = 5.0 * heat


## Nut i turned by `turn` and `up` (0 tight .. 1 free) its stud.
func set_nut(i: int, up: float, turn: float) -> void:
	nuts[i].transform = Transform3D(Basis(Vector3.BACK, turn), NUTS[i] + Vector3(0, 0, THREAD * up))
