extends SceneTree

## Rebuilds the horizon mountains (world/mountains/models/ridge_*.glb) into
## clean meshes the game loads ready-made (tools/build_scenes.gd
## _build_far_mountains). Offline only:
##   godot --headless --path . --script tools/make_ridges.gd
##
## - The "plain" ridges (their arches cut away) came out of the cut riddled
##   with holes. Each is rebuilt as a watertight heightfield: its top surface
##   rasterised from above, holes filled from their surroundings, the edges
##   dropping to the base. Its own colour map is baked onto the new mesh
##   (world/mountains/ridge_*_plain_color.png), straight down, so the
##   colours sit exactly where they were.
## - The arched ridges keep their geometry. The grey one has hairline cracks
##   between its pieces; its vertices are welded shut.
## - Every mesh gets levels of detail, so far ridges draw only a few
##   thousand triangles.
##
## Output: world/mountains/ridge_{green,grey}{,_plain}.res, plus the baked
## colour maps.

const SRC := "res://world/mountains/models/ridge_%s.glb"
const OUT := "res://world/mountains/ridge_%s.res"
const COLOR_OUT := "res://world/mountains/ridge_%s_color.png"
## Fine grid (rasterised heights and baked colour), cells across.
const FINE := 1024
## Mesh grid: one vertex every STEP fine cells.
const STEP := 4
## Holes up to about this many fine cells across are filled; beyond the
## outline the ground drops away.
const CLOSE := 14
## How far below the model's base the edges drop (model units).
const DROP := 0.03


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://world/mountains"))
	for n in ["green_plain", "grey_plain"]:
		_heightfield(n)
	for n in ["green", "grey"]:
		_welded(n)
	quit()


func _source(n: String) -> Array:
	var inst := (load(SRC % n) as PackedScene).instantiate()
	var mi := inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh: Mesh = mi.mesh
	var mat := mesh.surface_get_material(0) as BaseMaterial3D
	var arrays := mesh.surface_get_arrays(0)
	var tex_path: String = mat.albedo_texture.resource_path
	inst.free()
	return [arrays, tex_path, mesh.get_aabb()]


# --- The plain ridges: heightfields ------------------------------------------

func _heightfield(n: String) -> void:
	var t0 := Time.get_ticks_msec()
	var src := _source(n)
	var arrays: Array = src[0]
	var aabb: AABB = src[2]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# A margin all round, so the edges have room to drop.
	var x0 := aabb.position.x - 0.02
	var z0 := aabb.position.z - 0.02
	var cell := (aabb.size.x + 0.04) / FINE
	var w := FINE
	var h := int(ceil((aabb.size.z + 0.04) / cell))
	h += (STEP - h % STEP) % STEP
	var base := aabb.position.y
	var top := PackedFloat32Array()
	top.resize(w * h)
	top.fill(-1e9)
	var tu := PackedVector2Array()
	tu.resize(w * h)
	# Rasterise every triangle from above, keeping the highest surface.
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var pa := Vector2((a.x - x0) / cell, (a.z - z0) / cell)
		var pb := Vector2((b.x - x0) / cell, (b.z - z0) / cell)
		var pc := Vector2((c.x - x0) / cell, (c.z - z0) / cell)
		var den := (pb.y - pc.y) * (pa.x - pc.x) + (pc.x - pb.x) * (pa.y - pc.y)
		if absf(den) < 1e-9:
			continue
		var i0 := maxi(int(floor(minf(pa.x, minf(pb.x, pc.x)) - 0.5)), 0)
		var i1 := mini(int(ceil(maxf(pa.x, maxf(pb.x, pc.x)) - 0.5)), w - 1)
		var j0 := maxi(int(floor(minf(pa.y, minf(pb.y, pc.y)) - 0.5)), 0)
		var j1 := mini(int(ceil(maxf(pa.y, maxf(pb.y, pc.y)) - 0.5)), h - 1)
		for j in range(j0, j1 + 1):
			var py := j + 0.5
			for i in range(i0, i1 + 1):
				var px := i + 0.5
				var l1 := ((pb.y - pc.y) * (px - pc.x) + (pc.x - pb.x) * (py - pc.y)) / den
				var l2 := ((pc.y - pa.y) * (px - pc.x) + (pa.x - pc.x) * (py - pc.y)) / den
				var l3 := 1.0 - l1 - l2
				if l1 < -1e-4 or l2 < -1e-4 or l3 < -1e-4:
					continue
				var y := a.y * l1 + b.y * l2 + c.y * l3
				var k := j * w + i
				if y > top[k]:
					top[k] = y
					tu[k] = uvs[idx[t]] * l1 + uvs[idx[t + 1]] * l2 + uvs[idx[t + 2]] * l3
	var covered := PackedByteArray()
	covered.resize(w * h)
	for k in w * h:
		covered[k] = 1 if top[k] > -1e8 else 0
	# The ridge's outline: its covered cells, with holes closed.
	var inside := _erode(_dilate(covered, w, h, CLOSE), w, h, CLOSE)
	for k in w * h:
		if covered[k]:
			inside[k] = 1
	# Holes filled smoothly from their surroundings (pull-push).
	var weight := PackedFloat32Array()
	weight.resize(w * h)
	for k in w * h:
		weight[k] = 1.0 if covered[k] else 0.0
		if not covered[k]:
			top[k] = 0.0
	var filled := _pull_push(top, weight, w, h)
	# Colour: the model's own map at each cell's place on it.
	var img := Image.load_from_file(ProjectSettings.globalize_path(src[1]))
	img.convert(Image.FORMAT_RGB8)
	var r := PackedFloat32Array()
	var g := PackedFloat32Array()
	var bl := PackedFloat32Array()
	r.resize(w * h)
	g.resize(w * h)
	bl.resize(w * h)
	var iw := img.get_width()
	var ih := img.get_height()
	for k in w * h:
		if covered[k]:
			var col := _bilinear(img, tu[k].x * iw - 0.5, tu[k].y * ih - 0.5)
			r[k] = col.r
			g[k] = col.g
			bl[k] = col.b
	r = _pull_push(r, weight, w, h)
	g = _pull_push(g, weight, w, h)
	bl = _pull_push(bl, weight, w, h)
	var out := Image.create(w, h, false, Image.FORMAT_RGB8)
	for j in h:
		for i in w:
			var k := j * w + i
			out.set_pixel(i, j, Color(r[k], g[k], bl[k]))
	out.save_png(ProjectSettings.globalize_path(COLOR_OUT % n))
	_write_import(COLOR_OUT % n)
	# Edges drop smoothly to below the base outside the outline.
	var dist := _distance_out(inside, w, h)
	var fall := PackedFloat32Array()
	fall.resize(w * h)
	for k in w * h:
		var d := float(dist[k])
		var y := filled[k]
		if d > 0.0:
			y = lerpf(y, base - DROP, clampf(d / 6.0, 0.0, 1.0))
		fall[k] = y
	_save(_grid_mesh(fall, inside, dist, w, h, x0, z0, cell, base), n)
	var holes := 0
	for k in w * h:
		if inside[k] and not covered[k]:
			holes += 1
	print("%s: %dx%d, %d hole cells filled, %d ms" % [n, w, h, holes, Time.get_ticks_msec() - t0])


static func _bilinear(img: Image, x: float, y: float) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - xi
	var fy := y - yi
	var c00 := img.get_pixel(clampi(xi, 0, w - 1), clampi(yi, 0, h - 1))
	var c10 := img.get_pixel(clampi(xi + 1, 0, w - 1), clampi(yi, 0, h - 1))
	var c01 := img.get_pixel(clampi(xi, 0, w - 1), clampi(yi + 1, 0, h - 1))
	var c11 := img.get_pixel(clampi(xi + 1, 0, w - 1), clampi(yi + 1, 0, h - 1))
	return c00.lerp(c10, fx).lerp(c01.lerp(c11, fx), fy)


## Missing values filled smoothly from those around them: averaged down a
## pyramid, then pushed back up into the gaps.
static func _pull_push(v: PackedFloat32Array, wt: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	if w <= 1 and h <= 1:
		return v
	var cw := (w + 1) / 2
	var ch := (h + 1) / 2
	var cv := PackedFloat32Array()
	var cwt := PackedFloat32Array()
	cv.resize(cw * ch)
	cwt.resize(cw * ch)
	for j in h:
		for i in w:
			var k := j * w + i
			var ck := (j / 2) * cw + i / 2
			cv[ck] += v[k] * wt[k]
			cwt[ck] += wt[k]
	for ck in cw * ch:
		if cwt[ck] > 0.0:
			cv[ck] /= cwt[ck]
			cwt[ck] = minf(cwt[ck], 1.0)
	cv = _pull_push(cv, cwt, cw, ch)
	var out := v.duplicate()
	for j in h:
		for i in w:
			var k := j * w + i
			if wt[k] >= 1.0:
				continue
			# Bilinear from the coarse level.
			var fx := clampf((i - 0.5) * 0.5, 0.0, cw - 1.0)
			var fy := clampf((j - 0.5) * 0.5, 0.0, ch - 1.0)
			var xi := mini(int(fx), cw - 1)
			var yi := mini(int(fy), ch - 1)
			var x1 := mini(xi + 1, cw - 1)
			var y1 := mini(yi + 1, ch - 1)
			var ax := fx - xi
			var ay := fy - yi
			var c := lerpf(lerpf(cv[yi * cw + xi], cv[yi * cw + x1], ax), lerpf(cv[y1 * cw + xi], cv[y1 * cw + x1], ax), ay)
			out[k] = lerpf(c, v[k], wt[k])
	return out


static func _dilate(m: PackedByteArray, w: int, h: int, r: int) -> PackedByteArray:
	return _morph(m, w, h, r, 1)


static func _erode(m: PackedByteArray, w: int, h: int, r: int) -> PackedByteArray:
	return _morph(m, w, h, r, 0)


## Dilation (want 1) or erosion (want 0) by a square, done as two passes.
static func _morph(m: PackedByteArray, w: int, h: int, r: int, want: int) -> PackedByteArray:
	var a := m.duplicate()
	for j in h:
		var last := -100000
		var row := PackedByteArray()
		row.resize(w)
		# Distance to the nearest `want` cell along the row, both ways.
		for i in w:
			if m[j * w + i] == want:
				last = i
			row[i] = 1 if i - last <= r else 0
		last = 100000
		for i in range(w - 1, -1, -1):
			if m[j * w + i] == want:
				last = i
			if last - i <= r:
				row[i] = 1
		for i in w:
			a[j * w + i] = want if row[i] else 1 - want
	var b := a.duplicate()
	for i in w:
		var last := -100000
		var col := PackedByteArray()
		col.resize(h)
		for j in h:
			if a[j * w + i] == want:
				last = j
			col[j] = 1 if j - last <= r else 0
		last = 100000
		for j in range(h - 1, -1, -1):
			if a[j * w + i] == want:
				last = j
			if last - j <= r:
				col[j] = 1
		for j in h:
			b[j * w + i] = want if col[j] else 1 - want
	return b


## How many cells outside the outline each cell is (0 inside), roughly
## (chessboard distance, by two sweeps).
static func _distance_out(inside: PackedByteArray, w: int, h: int) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(w * h)
	for k in w * h:
		d[k] = 0 if inside[k] else 1 << 20
	for j in h:
		for i in w:
			var k := j * w + i
			if i > 0: d[k] = mini(d[k], d[k - 1] + 1)
			if j > 0: d[k] = mini(d[k], d[k - w] + 1)
			if i > 0 and j > 0: d[k] = mini(d[k], d[k - w - 1] + 1)
			if i < w - 1 and j > 0: d[k] = mini(d[k], d[k - w + 1] + 1)
	for j in range(h - 1, -1, -1):
		for i in range(w - 1, -1, -1):
			var k := j * w + i
			if i < w - 1: d[k] = mini(d[k], d[k + 1] + 1)
			if j < h - 1: d[k] = mini(d[k], d[k + w] + 1)
			if i < w - 1 and j < h - 1: d[k] = mini(d[k], d[k + w + 1] + 1)
			if i > 0 and j < h - 1: d[k] = mini(d[k], d[k + w - 1] + 1)
	return d


## The mesh: a vertex every STEP cells, UV the place on the colour map.
## Quads lying wholly on the dropped ground outside are left out.
func _grid_mesh(y: PackedFloat32Array, inside: PackedByteArray, dist: PackedInt32Array, w: int, h: int, x0: float, z0: float, cell: float, base: float) -> ArrayMesh:
	var gw := w / STEP + 1
	var gh := h / STEP + 1
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	pos.resize(gw * gh)
	uv.resize(gw * gh)
	var low := PackedByteArray()
	low.resize(gw * gh)
	for gj in gh:
		for gi in gw:
			var i := mini(gi * STEP, w - 1)
			var j := mini(gj * STEP, h - 1)
			# Averaged over the cells round the vertex, so it isn't jagged.
			var s := 0.0
			var c := 0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var ii := clampi(i + di, 0, w - 1)
					var jj := clampi(j + dj, 0, h - 1)
					s += y[jj * w + ii]
					c += 1
			var k := gj * gw + gi
			var hy := s / c
			var edge := gi == 0 or gj == 0 or gi == gw - 1 or gj == gh - 1
			if edge or dist[j * w + i] >= 6:
				hy = base - DROP
				low[k] = 1
			pos[k] = Vector3(x0 + gi * STEP * cell, hy, z0 + gj * STEP * cell)
			uv[k] = Vector2((gi * STEP + 0.5) / w, (gj * STEP + 0.5) / h)
	var index := PackedInt32Array()
	for gj in gh - 1:
		for gi in gw - 1:
			var a := gj * gw + gi
			var b := a + 1
			var c := a + gw
			var d := c + 1
			if low[a] and low[b] and low[c] and low[d]:
				continue
			# Split along the shorter diagonal in height, so ridgelines stay
			# sharp. Clockwise seen from above.
			if absf(pos[a].y - pos[d].y) < absf(pos[b].y - pos[c].y):
				index.append_array([a, b, d, a, d, c])
			else:
				index.append_array([a, b, c, b, d, c])
	return _finish(pos, uv, index)


# --- The arched ridges: welded ------------------------------------------------

func _welded(n: String) -> void:
	var t0 := Time.get_ticks_msec()
	var src := _source(n)
	var arrays: Array = src[0]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Its pieces' edges miss each other by a hair (up to about 0.0002 of
	# its width): vertices that close snap together (keeping their own UVs,
	# so the texture seams stay where they are). Its smallest triangles are
	# several times bigger than that, so none is lost.
	const TOL := 0.0002
	var pos := verts.duplicate()
	var grid := {}
	var snapped := 0
	for v in pos.size():
		var p := pos[v]
		var key := Vector3i((p / TOL).round())
		var hit := -1
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					for o: int in grid.get(key + Vector3i(dx, dy, dz), []):
						if pos[o].distance_to(p) < TOL:
							hit = o
		if hit >= 0:
			if pos[hit] != p:
				snapped += 1
			pos[v] = pos[hit]
		else:
			if not grid.has(key):
				grid[key] = []
			grid[key].append(v)
	var open_before := _open_vertices(verts, idx).size()
	# Triangles squashed to nothing by the snap are dropped.
	var index := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var a := pos[idx[t]]
		var b := pos[idx[t + 1]]
		var c := pos[idx[t + 2]]
		if (b - a).cross(c - a).length() > 1e-12:
			index.append_array([idx[t], idx[t + 1], idx[t + 2]])
	_save(_finish(pos, uvs, index, true), n)
	print("%s: vertices on cracks %d -> %d" % [n, open_before, _open_vertices(pos, index).size()])
	print("%s: %d vertices snapped, %d of %d triangles kept, %d ms" % [n, snapped, index.size() / 3, idx.size() / 3, Time.get_ticks_msec() - t0])


## The vertices on edges only one triangle uses (by position).
static func _open_vertices(pos: PackedVector3Array, idx: PackedInt32Array) -> Array:
	var id := {}
	var canon := PackedInt32Array()
	canon.resize(pos.size())
	for v in pos.size():
		var key := Vector3i((pos[v] * 1e6).round())
		if not id.has(key):
			id[key] = v
		canon[v] = id[key]
	var count := {}
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := canon[idx[t + e]]
			var b := canon[idx[t + (e + 1) % 3]]
			var k := Vector2i(mini(a, b), maxi(a, b))
			count[k] = count.get(k, 0) + 1
	var open := {}
	for k: Vector2i in count:
		if count[k] == 1:
			open[k.x] = true
			open[k.y] = true
	# Every vertex sharing an open position.
	var out := []
	for v in pos.size():
		if open.has(canon[v]):
			out.append(v)
	return out


# --- Shared -------------------------------------------------------------------

## Smooth normals by position (so welded seams shade as one surface),
## tangents, and levels of detail.
func _finish(pos: PackedVector3Array, uv: PackedVector2Array, index: PackedInt32Array, weld_normals := false) -> ArrayMesh:
	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	for t in range(0, index.size(), 3):
		var a := pos[index[t]]
		var b := pos[index[t + 1]]
		var c := pos[index[t + 2]]
		# Clockwise front faces: (c - a) x (b - a) points out.
		var f := (c - a).cross(b - a)
		for e in 3:
			nrm[index[t + e]] += f
	if weld_normals:
		var sum := {}
		for v in pos.size():
			sum[pos[v]] = sum.get(pos[v], Vector3.ZERO) + nrm[v]
		for v in pos.size():
			nrm[v] = sum[pos[v]]
	for v in nrm.size():
		nrm[v] = nrm[v].normalized() if nrm[v].length_squared() > 0.0 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_tangents()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


func _save(mesh: ArrayMesh, n: String) -> void:
	var path := OUT % n
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	print("  saved %s: %d triangles" % [path, (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])


## The colour maps import like the models' own: compressed, with mipmaps.
func _write_import(res_path: String) -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path(res_path) + ".import", FileAccess.WRITE)
	f.store_string("""[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="%s"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
""" % res_path)
