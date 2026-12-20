class_name Hardware
extends RefCounted

## Small machined hardware built in code, smooth-shaded so polished metal
## catches light the way the real thing does: a chamfered hex nut, a
## threaded stud, washers and lathe-turned parts, and lofted handles. Used
## by the heater panel (heater_panel_model.gd) and the ratchet
## (ratchet_model.gd). Materials: machined_metal.gdshader.
##
## Every mesh's winding is set from an outward hint, so Godot's clockwise
## front faces always face out.

const METAL := preload("res://interactables/heater/machined_metal.gdshader")
const COS30 := 0.8660254
const COT30 := 1.7320508


## Triangles with per-corner normals and UVs, wound to face out.
class Mesher:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, out := Vector3.ZERO) -> void:
		var g := (b - a).cross(c - a)
		if g.length_squared() < 1e-24:
			return
		var hint := out if out != Vector3.ZERO else na + nb + nc
		# Godot: front faces wind clockwise, i.e. (b-a)x(c-a) points inward.
		if g.dot(hint) > 0.0:
			var t := b
			b = c
			c = t
			var tn := nb
			nb = nc
			nc = tn
			var tu := ub
			ub = uc
			uc = tu
		v.append_array([a, b, c])
		n.append_array([na, nb, nc])
		uv.append_array([ua, ub, uc])

	## A grid of points (rows of equal length), smooth normals from the
	## faces round each point, each face facing `hint(centre, row)`.
	## Repeat a row to put a crease there.
	func grid(rows: Array, closed: bool, hint: Callable, uvs: Array = []) -> void:
		var nr := rows.size()
		var nc: int = (rows[0] as PackedVector3Array).size()
		var cols := nc if closed else nc - 1
		var acc := []
		for j in nr:
			var a := PackedVector3Array()
			a.resize(nc)
			acc.append(a)
		var faces := []
		for j in nr - 1:
			var r0: PackedVector3Array = rows[j]
			var r1: PackedVector3Array = rows[j + 1]
			for i in cols:
				var i1 := (i + 1) % nc
				var p00 := r0[i]
				var p01 := r0[i1]
				var p10 := r1[i]
				var p11 := r1[i1]
				var fn := (p11 - p00).cross(p01 - p10)
				if fn.length_squared() < 1e-26:
					continue
				var c := (p00 + p01 + p10 + p11) * 0.25
				var h: Vector3 = hint.call(c, j)
				if fn.dot(h) < 0.0:
					fn = -fn
				faces.append([j, i, i1, fn])
				for k in [[j, i], [j, i1], [j + 1, i], [j + 1, i1]]:
					var arr: PackedVector3Array = acc[k[0]]
					arr[k[1]] += fn
					acc[k[0]] = arr
		for f in faces:
			var j: int = f[0]
			var i: int = f[1]
			var i1: int = f[2]
			var fn: Vector3 = f[3]
			var r0: PackedVector3Array = rows[j]
			var r1: PackedVector3Array = rows[j + 1]
			var a0: PackedVector3Array = acc[j]
			var a1: PackedVector3Array = acc[j + 1]
			var u0 := _uv(uvs, j, i, nc, nr, false)
			var u1 := _uv(uvs, j, i1, nc, nr, i1 == 0)
			var u2 := _uv(uvs, j + 1, i, nc, nr, false)
			var u3 := _uv(uvs, j + 1, i1, nc, nr, i1 == 0)
			var n00 := _nz(a0[i], fn)
			var n01 := _nz(a0[i1], fn)
			var n10 := _nz(a1[i], fn)
			var n11 := _nz(a1[i1], fn)
			tri(r0[i], r1[i], r1[i1], n00, n10, n11, u0, u2, u3, fn)
			tri(r0[i], r1[i1], r0[i1], n00, n11, n01, u0, u3, u1, fn)

	static func _nz(a: Vector3, f: Vector3) -> Vector3:
		return a.normalized() if a.length_squared() > 1e-30 else f.normalized()

	static func _uv(uvs: Array, j: int, i: int, nc: int, nr: int, wrap: bool) -> Vector2:
		var vv: float = uvs[j] if j < uvs.size() else float(j) / maxf(1.0, nr - 1.0)
		return Vector2(1.0 if wrap else float(i) / nc, vv)

	func commit(mat: Material, mesh: ArrayMesh = null) -> ArrayMesh:
		if mesh == null:
			mesh = ArrayMesh.new()
		if v.is_empty():
			return mesh
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		return mesh


# ------------------------------------------------------------- materials ---

## zinc (plated steel: nuts, washers), brass, chrome (polished tools),
## satin (brushed chrome), oxide (black steel).
static func metal(kind: String, units := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = METAL
	m.set_shader_parameter("units_to_metres", units)
	match kind:
		"zinc":
			m.set_shader_parameter("base_color", Color(0.74, 0.74, 0.71))
			m.set_shader_parameter("roughness", 0.3)
			m.set_shader_parameter("iridescence", 0.45)
			m.set_shader_parameter("grime", 0.4)
			m.set_shader_parameter("rust", 0.12)
			m.set_shader_parameter("grain_density", 2400.0)
		"brass":
			m.set_shader_parameter("base_color", Color(0.86, 0.66, 0.36))
			m.set_shader_parameter("roughness", 0.27)
			m.set_shader_parameter("grime", 0.5)
			m.set_shader_parameter("grime_color", Color(0.12, 0.09, 0.04))
			m.set_shader_parameter("rust_color", Color(0.2, 0.3, 0.2))
			m.set_shader_parameter("rust", 0.18)
			m.set_shader_parameter("grain_density", 2000.0)
		"chrome":
			m.set_shader_parameter("base_color", Color(0.9, 0.9, 0.92))
			m.set_shader_parameter("roughness", 0.07)
			m.set_shader_parameter("roughness_variation", 0.1)
			m.set_shader_parameter("smudges", 0.6)
			m.set_shader_parameter("grime", 0.12)
			m.set_shader_parameter("finish", 2)
			m.set_shader_parameter("grain_strength", 0.15)
		"satin":
			m.set_shader_parameter("base_color", Color(0.84, 0.84, 0.86))
			m.set_shader_parameter("roughness", 0.22)
			m.set_shader_parameter("finish", 1)
			m.set_shader_parameter("grain_density", 3000.0)
			m.set_shader_parameter("grime", 0.2)
		"oxide":
			m.set_shader_parameter("base_color", Color(0.13, 0.13, 0.135))
			m.set_shader_parameter("metallic", 0.85)
			m.set_shader_parameter("roughness", 0.38)
			m.set_shader_parameter("finish", 2)
			m.set_shader_parameter("grime", 0.2)
	return m


# ---------------------------------------------------------------- shapes ---

## A solid of revolution round Z. `profile` is (radius, z) points walked
## top, outside, bottom (the solid on the walker's right: normals come out
## as (-dz, dr)); repeat a point for a crease. UV v runs along the profile.
static func lathe(m: Mesher, profile: Array, segs: int, xf := Transform3D.IDENTITY) -> void:
	var rows := []
	var vs := []
	var total := 0.0
	for j in profile.size():
		if j > 0:
			total += (profile[j] as Vector2).distance_to(profile[j - 1])
		vs.append(total)
	for j in profile.size():
		var p: Vector2 = profile[j]
		var row := PackedVector3Array()
		for i in segs:
			var a := TAU * i / segs
			row.append(xf * Vector3(cos(a) * p.x, sin(a) * p.x, p.y))
		rows.append(row)
		vs[j] = vs[j] / maxf(total, 1e-9)
	var basis := xf.basis
	var hint := func(c: Vector3, j: int) -> Vector3:
		var a: Vector2 = profile[j]
		var b: Vector2 = profile[mini(j + 1, profile.size() - 1)]
		var d := b - a
		var local := xf.affine_inverse() * c
		var radial := Vector2(local.x, local.y).normalized()
		return basis * Vector3(radial.x * -d.y, radial.y * -d.y, d.x)
	m.grid(rows, true, hint, vs)


## A rounded bar swept along a path: `pts` centres, `half` (half width
## along `side`, half thickness along `up`) per point; its cross-section is
## a superellipse (p about 3.5: a rounded rectangle without seams). The
## ends are closed off with a dome of `cap` sections.
static func loft(m: Mesher, pts: Array, half: Array, side: Vector3, up: Vector3, segs := 24, p := 3.5) -> void:
	var rows := []
	var centres := []
	var vs := []
	var total := 0.0
	for j in pts.size():
		if j > 0:
			total += (pts[j] as Vector3).distance_to(pts[j - 1])
		vs.append(total)
	for j in pts.size():
		var c: Vector3 = pts[j]
		var h: Vector2 = half[j]
		var row := PackedVector3Array()
		for i in segs:
			var t := TAU * i / segs
			var cx := cos(t)
			var sy := sin(t)
			var x := signf(cx) * pow(absf(cx), 2.0 / p) * h.x
			var y := signf(sy) * pow(absf(sy), 2.0 / p) * h.y
			row.append(c + side * x + up * y)
		rows.append(row)
		centres.append(c)
		vs[j] = vs[j] / maxf(total, 1e-9)
	var hint := func(c: Vector3, j: int) -> Vector3:
		var a: Vector3 = centres[j]
		var b: Vector3 = centres[mini(j + 1, centres.size() - 1)]
		var axis := (b - a).normalized() if b.distance_to(a) > 1e-9 else Vector3.ZERO
		var d := c - (a + b) * 0.5
		var radial := d - axis * d.dot(axis)
		# The end domes: their faces lean out along the path too.
		if j == 0:
			radial -= axis * radial.length()
		elif j >= centres.size() - 2:
			radial += axis * radial.length()
		return radial
	m.grid(rows, true, hint, vs)


## Hex nut round Z, centred: across flats `af`, height `h`, a 30 degree
## chamfer on both faces down to a bearing circle of radius `bear`, a
## threaded hole of radius `hole` (its bore and a countersink).
static func hex_nut(m: Mesher, af: float, h: float, hole: float, bear := -1.0, sub := 10) -> void:
	var ap := af * 0.5
	var big := ap / COS30
	if bear < 0.0:
		bear = ap * 0.96
	var zc := (big - bear) / COT30           # chamfer depth at the corners
	var zs := []
	var top := h * 0.5
	for k in 9:
		zs.append(top - zc * k / 8.0)
	for k in range(8, -1, -1):
		zs.append(-top + zc * k / 8.0)
	for side in 6:
		var phi := side * PI / 3.0
		var flat := Vector3(cos(phi), sin(phi), 0)
		var rows := []
		var kinds := []
		for z: float in zs:
			var row := PackedVector3Array()
			var ks := []
			for s in sub + 1:
				var th := phi - PI / 6.0 + (PI / 3.0) * s / sub
				var rh := ap / cos(th - phi)
				var rc := bear + (top - absf(z)) * COT30
				var r := minf(rh, rc)
				row.append(Vector3(cos(th) * r, sin(th) * r, z))
				ks.append(rh <= rc + 1e-7)
			rows.append(row)
			kinds.append(ks)
		for j in rows.size() - 1:
			var r0: PackedVector3Array = rows[j]
			var r1: PackedVector3Array = rows[j + 1]
			for s in sub:
				var quad := [r0[s], r0[s + 1], r1[s + 1], r1[s]]
				var cen: Vector3 = (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
				var on_flat: bool = (kinds[j][s] and kinds[j][s + 1] and kinds[j + 1][s] and kinds[j + 1][s + 1]) or absf(cen.z) < top - zc
				var ns := []
				for q: Vector3 in quad:
					if on_flat:
						ns.append(flat)
					else:
						var rad := Vector2(q.x, q.y).normalized()
						ns.append(Vector3(rad.x * 0.5, rad.y * 0.5, signf(cen.z) * COS30).normalized())
				m.tri(quad[0], quad[1], quad[2], ns[0], ns[1], ns[2], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, ns[0] + ns[2])
				m.tri(quad[0], quad[2], quad[3], ns[0], ns[2], ns[3], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, ns[0] + ns[2])
	# The two bearing faces (annulus, countersunk hole) and the bore.
	var segs := 6 * sub
	var cs := hole * 1.18
	for face in [1.0, -1.0]:
		var z: float = top * face
		var nf := Vector3(0, 0, face)
		for i in segs:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			var o0 := Vector3(cos(a0) * bear, sin(a0) * bear, z)
			var o1 := Vector3(cos(a1) * bear, sin(a1) * bear, z)
			var i0 := Vector3(cos(a0) * cs, sin(a0) * cs, z)
			var i1 := Vector3(cos(a1) * cs, sin(a1) * cs, z)
			m.tri(o0, o1, i1, nf, nf, nf, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), nf)
			m.tri(o0, i1, i0, nf, nf, nf, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), nf)
			# Countersink: a short cone into the bore.
			var d0 := Vector3(cos(a0) * hole, sin(a0) * hole, z - face * (cs - hole))
			var d1 := Vector3(cos(a1) * hole, sin(a1) * hole, z - face * (cs - hole))
			var nc0 := Vector3(-cos(a0) * 0.7, -sin(a0) * 0.7, face * 0.7).normalized()
			var nc1 := Vector3(-cos(a1) * 0.7, -sin(a1) * 0.7, face * 0.7).normalized()
			m.tri(i0, i1, d1, nc0, nc1, nc1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, nc0 + nc1)
			m.tri(i0, d1, d0, nc0, nc1, nc0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, nc0 + nc1)
	var zb := top - (cs - hole)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var n0 := Vector3(-cos(a0), -sin(a0), 0)
		var n1 := Vector3(-cos(a1), -sin(a1), 0)
		var p00 := Vector3(cos(a0) * hole, sin(a0) * hole, zb)
		var p01 := Vector3(cos(a1) * hole, sin(a1) * hole, zb)
		var p10 := Vector3(cos(a0) * hole, sin(a0) * hole, -zb)
		var p11 := Vector3(cos(a1) * hole, sin(a1) * hole, -zb)
		m.tri(p00, p01, p11, n0, n1, n1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, n0 + n1)
		m.tri(p00, p11, p10, n0, n1, n0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, n0 + n1)


## A threaded stud along +Z from z0: major radius `r`, V threads of
## `pitch` and `depth`, a chamfered end.
static func threaded_rod(m: Mesher, r: float, length: float, pitch: float, depth: float, z0 := 0.0, segs := 28) -> void:
	var per := 8
	var turns := int(ceil(length / pitch))
	var nrows := turns * per
	var rows := []
	var vs := []
	var chamfer := pitch * 0.7
	for j in nrows + 1:
		var z := z0 + length * float(j) / nrows
		var row := PackedVector3Array()
		for i in segs:
			var a := TAU * i / segs
			var f := fposmod((z - z0) / pitch - float(i) / segs, 1.0)
			# V thread, crests and roots slightly flattened.
			var v := clampf(absf(2.0 * f - 1.0) * 1.15 - 0.075, 0.0, 1.0)
			var rr := r - depth * (1.0 - v)
			# The end's chamfer.
			var to_end := z0 + length - z
			if to_end < chamfer:
				rr = minf(rr, r - depth - (chamfer - to_end) * 0.9)
			row.append(Vector3(cos(a) * rr, sin(a) * rr, z))
		rows.append(row)
		vs.append(float(j) / nrows)
	var top_r := r - depth - chamfer * 0.9
	var cap := PackedVector3Array()
	for i in segs:
		cap.append(Vector3(0, 0, z0 + length))
	rows.append(cap)
	vs.append(1.0)
	var hint := func(c: Vector3, j: int) -> Vector3:
		if j >= nrows:
			return Vector3(0, 0, 1)
		return Vector3(c.x, c.y, 0.0)
	m.grid(rows, true, hint, vs)
	if top_r < 0.0:
		push_warning("threaded_rod: chamfer larger than the rod")


## A flat washer round Z: rounded edges, from z 0 up to `t`.
static func washer(m: Mesher, inner: float, outer: float, t: float, segs := 48) -> void:
	var e := minf(t * 0.35, (outer - inner) * 0.2)
	var prof := [Vector2(inner + e, t), Vector2(outer - e, t), Vector2(outer - e * 0.3, t - e * 0.3),
		Vector2(outer, t - e), Vector2(outer, e), Vector2(outer - e * 0.3, e * 0.3), Vector2(outer - e, 0.0),
		Vector2(inner + e, 0.0), Vector2(inner + e * 0.3, e * 0.3), Vector2(inner, e), Vector2(inner, t - e),
		Vector2(inner + e * 0.3, t - e * 0.3), Vector2(inner + e, t)]
	lathe(m, prof, segs)
