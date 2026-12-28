class_name RepairParts
extends RefCounted

## Materials and small shapes shared by Meki's hatch (meki_hatch.gd), the
## glass fuses (glass_fuse.gd) and the bench scanner (bench_scanner.gd).
## Everything is in metres and aged with the routing board's shader
## (interactables/routing/aged_part.gdshader): rust, grime, rubbed edges.

const AGED := preload("res://interactables/routing/aged_part.gdshader")


## Triangles kept apart by material, then made into one mesh.
class Kit:
	var parts := {}

	func on(mat: String) -> Hardware.Mesher:
		if not parts.has(mat):
			parts[mat] = Hardware.Mesher.new()
		return parts[mat]

	func commit(parent: Node, node_name: String, mats: Dictionary) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for mat: String in parts:
			var m: Hardware.Mesher = parts[mat]
			if m.v.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = m.v
			arrays[Mesh.ARRAY_NORMAL] = m.n
			arrays[Mesh.ARRAY_TEX_UV] = m.uv
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mats[mat])
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = mesh
		parent.add_child(mi)
		return mi


static func aged(color: Color, metal: float, rough: float, o := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = AGED
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("vary", 0.0)
	m.set_shader_parameter("rust", float(o.get("rust", 0.3)))
	m.set_shader_parameter("grime", float(o.get("grime", 0.4)))
	m.set_shader_parameter("rust_tone", o.get("tone", Color(0.37, 0.225, 0.125)))
	for k: String in ["runs", "wear", "painted"]:
		m.set_shader_parameter(k, float(o.get(k, 0.0)))
	var fire: Vector3 = o.get("fire", Vector3.ZERO)
	m.set_shader_parameter("fire", fire)
	m.set_shader_parameter("burns", 1.0 if fire.z > 0.0 else 0.0)
	m.set_shader_parameter("own_fire", fire.z > 0.0)
	return m


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.25
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func box(m: Hardware.Mesher, c: Vector3, s: Vector3, e := 0.0008, xf := Transform3D.IDENTITY) -> void:
	RoutingBoard._box(m, c, s, minf(e, s[s.min_axis_index()] * 0.4), xf)


## A cylinder of radius r from a to b, its ends' edges broken.
static func rod(m: Hardware.Mesher, a: Vector3, b: Vector3, r: float, segs := 16) -> void:
	var z := (b - a).normalized()
	var x := z.cross(Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT).normalized()
	var l := a.distance_to(b)
	var e := minf(r * 0.2, l * 0.2)
	Hardware.lathe(m, [Vector2(0, l), Vector2(r - e, l), Vector2(r - e, l), Vector2(r, l - e), Vector2(r, l - e),
		Vector2(r, e), Vector2(r, e), Vector2(r - e, 0), Vector2(r - e, 0), Vector2(0, 0)], segs, Transform3D(Basis(x, z.cross(x), z), a))


## A smooth curve through the points (for wires).
static func curve(pts: Array, steps := 6) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in pts.size() - 1:
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
		for k in steps:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(k) / steps))
	out.append(pts[-1])
	return out


static func wire(m: Hardware.Mesher, pts: Array, r: float) -> void:
	RoutingBoard._tube(m, curve(pts), r, 8)


## A slotted screw head standing on `at`, facing +Z.
static func screw(k: Kit, at: Vector3, r: float, turn: float) -> void:
	var h := r * 0.55
	Hardware.lathe(k.on("Zinc"), [Vector2(0, h), Vector2(r * 0.75, h), Vector2(r, h * 0.6), Vector2(r, h * 0.6), Vector2(r, 0)], 14, Transform3D(Basis.IDENTITY, at))
	box(k.on("Dark"), Vector3.ZERO, Vector3(r * 1.7, r * 0.28, 0.0003), 0.0001, Transform3D(Basis(Vector3.BACK, turn), at + Vector3(0, 0, h)))
