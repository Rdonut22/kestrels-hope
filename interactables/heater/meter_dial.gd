class_name MeterDial
extends Node

## A sharp face for the heater panel's voltmeter, drawn once in 2D at high
## resolution (aged cream card, 0-600 V scale, red band at the top end, a
## big V, the maker's name, foxing and stains), then baked to a mipmapped
## texture on the given material's `albedo_texture`. The meter's own painted
## face was too soft up close and had its needle painted on.
##
## Lengths are in the dial's units (heater_panel_model.gd): `size` is the
## face, `pivot` the needle's pivot from the face's bottom-left corner,
## `radius` the needle's length.

const PX := 1024
const FONT_SERIF := preload("res://ui/fonts/LiberationSerif-Bold.ttf")
const FONT_PLAIN := preload("res://ui/fonts/LiberationSerif-Regular.ttf")

var _mat: ShaderMaterial
var _vp: SubViewport


static func attach(parent: Node, mat: ShaderMaterial, size: Vector2, pivot: Vector2, radius: float,
		a0: float, a1: float) -> void:
	var d := MeterDial.new()
	d.name = "DialPainter"
	d._mat = mat
	parent.add_child(d)
	d._paint(size, pivot, radius, a0, a1)


func _paint(size: Vector2, pivot: Vector2, radius: float, a0: float, a1: float) -> void:
	var k := PX / size.x
	_vp = SubViewport.new()
	_vp.size = Vector2i(PX, int(size.y * k))
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.disable_3d = true
	add_child(_vp)
	var face := _Face.new()
	face.size = Vector2(_vp.size)
	face.pivot = Vector2(pivot.x * k, (size.y - pivot.y) * k)
	face.radius = radius * k
	face.a0 = a0
	face.a1 = a1
	_vp.add_child(face)
	# Live until baked (a headless run never bakes, and keeps this).
	_mat.set_shader_parameter("albedo_texture", _vp.get_texture())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	_mat.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(img))
	_vp.queue_free()


class _Face extends Control:
	var pivot := Vector2.ZERO
	var radius := 400.0
	var a0 := -0.87
	var a1 := 0.87

	func _ready() -> void:
		queue_redraw()

	func _at(angle: float, r: float) -> Vector2:
		return pivot + Vector2(sin(angle), -cos(angle)) * r

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		# Aged card: warm cream, darker and yellower to the edges.
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.86, 0.82, 0.72))
		for i in 14:
			var t := i / 14.0
			var inset := t * minf(size.x, size.y) * 0.5
			draw_rect(Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0),
				Color(0.9, 0.87, 0.78, 0.06 + t * 0.02))
		# Stains: soft brown blotches, a tea ring, foxing.
		for i in 26:
			var c := Vector2(rng.randf() * size.x, rng.randf() * size.y)
			var r := rng.randf_range(20.0, 110.0)
			for j in 5:
				draw_circle(c, r * (1.0 - j * 0.18), Color(0.55, 0.42, 0.25, rng.randf_range(0.012, 0.03)))
		var ring := Vector2(size.x * 0.78, size.y * 0.3)
		draw_arc(ring, 120.0, 0.3, 5.2, 64, Color(0.5, 0.36, 0.2, 0.12), 6.0, true)
		draw_arc(ring, 116.0, 0.5, 4.6, 64, Color(0.5, 0.36, 0.2, 0.06), 3.0, true)
		for i in 140:
			draw_circle(Vector2(rng.randf() * size.x, rng.randf() * size.y), rng.randf_range(0.8, 3.5),
				Color(0.45, 0.3, 0.15, rng.randf_range(0.08, 0.3)))
		var ink := Color(0.07, 0.065, 0.06)
		# The scale: a main arc, minor ticks every 10 V, longer every 50,
		# longest every 100 with its number.
		draw_arc(pivot, radius, -PI / 2 + a0, -PI / 2 + a1, 160, ink, 4.0, true)
		draw_arc(pivot, radius - 14.0, -PI / 2 + a0 + (a1 - a0) * 5.0 / 6.0, -PI / 2 + a1, 48, Color(0.62, 0.1, 0.07), 12.0, true)
		for v in 61:
			var a := a0 + (a1 - a0) * v / 60.0
			var long := 18.0
			var w := 2.5
			if v % 10 == 0:
				long = 46.0
				w = 5.0
			elif v % 5 == 0:
				long = 30.0
				w = 3.5
			draw_line(_at(a, radius), _at(a, radius + long), ink, w, true)
			if v % 10 == 0:
				var txt := str(v * 10)
				var fs := 54
				var tw := FONT_SERIF.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var p := _at(a, radius + 92.0)
				draw_string(FONT_SERIF, p + Vector2(-tw * 0.5, 18.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		var v_size := 150
		var vw := FONT_SERIF.get_string_size("V", HORIZONTAL_ALIGNMENT_LEFT, -1, v_size).x
		draw_string(FONT_SERIF, pivot + Vector2(-vw * 0.5, -radius * 0.38), "V", HORIZONTAL_ALIGNMENT_LEFT, -1, v_size, ink)
		var sub := "D.C. VOLTS"
		var sw := FONT_PLAIN.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string(FONT_PLAIN, pivot + Vector2(-sw * 0.5, -radius * 0.26), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ink)
		draw_string(FONT_PLAIN, Vector2(36, size.y - 34), "EASTMAN ELEC. CO.", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(ink, 0.85))
		draw_string(FONT_PLAIN, Vector2(size.x - 210, size.y - 34), "No. 4471  KH", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(ink, 0.85))
		# The needle's pivot well, a dark half-disc the needle sits in.
		draw_circle(pivot, 86.0, Color(0.12, 0.11, 0.1))
		draw_arc(pivot, 86.0, PI, TAU, 48, Color(0.3, 0.28, 0.25), 4.0, true)
