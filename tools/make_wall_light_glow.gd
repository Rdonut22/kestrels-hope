extends SceneTree

## Makes ship/models/wall_light/wall_light_glow.png, the glow mask for the
## user's ceiling light (ship/ceiling_light.gd): white only on the bulb.
##   godot --headless --path . --script tools/make_wall_light_glow.gd
##
## The bulb is the long pale diffuser on the model's front (+Z) face between
## its two end brackets. Each triangle inside that box is drawn into the
## texture's UV space, and within it only the pale diffuser pixels light, so
## the housing, screws and brackets stay dark.

const MODEL := "res://ship/models/wall_light/wall_light.glb"
const ALBEDO := "res://ship/models/wall_light/wall_light_0.jpg"
const OUT := "res://ship/models/wall_light/wall_light_glow.png"
## The bulb on the model (its own units: 1.9 long along Y, plate at -Z).
const BULB_MIN := Vector3(-0.115, -0.44, 0.0)
const BULB_MAX := Vector3(0.115, 0.48, 0.25)
## Diffuser pixels are pale: this luminance and up glows fully.
const PALE := Vector2(0.38, 0.55)


func _initialize() -> void:
	var sc: Node = (load(MODEL) as PackedScene).instantiate()
	var mi := sc.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var img := (load(ALBEDO) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var W := img.get_width()
	var H := img.get_height()
	var lum := PackedByteArray()
	lum.resize(W * H)
	var src := img.get_data() if img.get_format() == Image.FORMAT_RGB8 else PackedByteArray()
	if src.is_empty():
		img.convert(Image.FORMAT_RGB8)
		src = img.get_data()
	for i in W * H:
		lum[i] = int(0.2126 * src[i * 3] + 0.7152 * src[i * 3 + 1] + 0.0722 * src[i * 3 + 2])
	var mask := PackedByteArray()
	mask.resize(W * H)
	var box := AABB(BULB_MIN, BULB_MAX - BULB_MIN)
	var tris := 0
	for t in range(0, idx.size(), 3):
		var a := v[idx[t]]
		var b := v[idx[t + 1]]
		var c := v[idx[t + 2]]
		if not (box.has_point(a) and box.has_point(b) and box.has_point(c)):
			continue
		tris += 1
		_fill(mask, lum, W, H, uv[idx[t]] * Vector2(W, H), uv[idx[t + 1]] * Vector2(W, H), uv[idx[t + 2]] * Vector2(W, H))
	# Grow a pixel so the bulb's UV seams don't show a dark line.
	var grown := mask.duplicate()
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var i := y * W + x
			if mask[i] == 0:
				var m := maxi(maxi(mask[i - 1], mask[i + 1]), maxi(mask[i - W], mask[i + W]))
				if m > 0:
					grown[i] = m
	var out := Image.create_from_data(W, H, false, Image.FORMAT_L8, grown)
	out.save_png(OUT)
	var lit := 0
	for p in grown:
		if p > 127:
			lit += 1
	print("bulb triangles %d, lit %.2f%% of the texture" % [tris, 100.0 * lit / (W * H)])
	quit()


## Draws one triangle (in pixels) into the mask, pale pixels only.
func _fill(mask: PackedByteArray, lum: PackedByteArray, W: int, H: int, p0: Vector2, p1: Vector2, p2: Vector2) -> void:
	var x0 := clampi(int(floor(minf(p0.x, minf(p1.x, p2.x)))), 0, W - 1)
	var x1 := clampi(int(ceil(maxf(p0.x, maxf(p1.x, p2.x)))), 0, W - 1)
	var y0 := clampi(int(floor(minf(p0.y, minf(p1.y, p2.y)))), 0, H - 1)
	var y1 := clampi(int(ceil(maxf(p0.y, maxf(p1.y, p2.y)))), 0, H - 1)
	var area := (p1 - p0).cross(p2 - p0)
	if absf(area) < 1e-6:
		return
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var w0 := (p1 - p).cross(p2 - p) / area
			var w1 := (p2 - p).cross(p0 - p) / area
			var w2 := 1.0 - w0 - w1
			if w0 < -0.02 or w1 < -0.02 or w2 < -0.02:
				continue
			var i := y * W + x
			var k := clampf((lum[i] / 255.0 - PALE.x) / (PALE.y - PALE.x), 0.0, 1.0)
			mask[i] = maxi(mask[i], int(k * 255.0))
