extends Interactable

## The desk display in Gana's quarters: the emergency beacon. Its screen
## always shows the mayday Gana sent 43 days ago, still going out, and that
## nothing has ever come back. Using it leans Gana's view in to read it (no
## dialogue). Reading it opens the way out of the quarters in the opening
## (GameState.opening_locked, flag "beacon_checked").
##
## The screen is drawn into a SubViewport and shown on a quad laid over the
## face of the generated "Screen" box (tools/build_scenes.gd), which faces
## the room (-X).

const SENT_DAYS := 43
const TRANSMISSION := [
	"Mayday, this is the Kestrel.",
	"We've been attacked by pirates off our mining course near Aphelion. Requesting extraction.",
]
const SCREEN_PX := Vector2i(720, 480)
const AMBER := Color(1.0, 0.66, 0.24)
const AMBER_DIM := Color(0.62, 0.38, 0.12)
const RED := Color(1.0, 0.36, 0.22)
## How long the view stays on the screen, and how far in front of it the
## eye sits (metres).
const READ_SECS := 6.5
const READ_DIST := 0.62

var _reading := false
var _vp: SubViewport
var _status: Label
var _reply: Label
var _cursor: Label
var _cam: Camera3D
var _face := Transform3D.IDENTITY   # the screen's face, centre and facing (-X)


func _ready() -> void:
	if prompt == "Use" or prompt == "Desk display":
		prompt = "Emergency beacon"
	_build_screen.call_deferred()


func can_interact(_player: Node) -> bool:
	return not _reading


func _process(_delta: float) -> void:
	if not _status:
		return
	var t := Time.get_ticks_msec()
	_status.modulate.a = 1.0 if (t / 700) % 2 == 0 else 0.35
	_cursor.visible = (t / 450) % 2 == 0
	_reply.modulate.a = 0.75 + 0.25 * sin(t * 0.004)


# ---------- the screen ----------

func _build_screen() -> void:
	var box := get_node_or_null("Screen") as MeshInstance3D
	var size := Vector3(0.04, 0.5, 0.75)
	var centre := Vector3(0.22, 0.65, 0.0)
	if box:
		centre = box.position
		if box.mesh is BoxMesh:
			size = (box.mesh as BoxMesh).size
	# Just proud of the box's room-side face, a small bezel left round it.
	var quad_size := Vector2(size.z - 0.04, size.y - 0.04)
	_face = Transform3D(Basis(Vector3.UP, -PI / 2), centre - Vector3(size.x / 2.0 + 0.002, 0, 0))
	_vp = SubViewport.new()
	_vp.size = SCREEN_PX
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_vp.add_child(_screen_ui())
	var quad := MeshInstance3D.new()
	quad.name = "BeaconScreen"
	var qm := QuadMesh.new()
	qm.size = quad_size
	quad.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _vp.get_texture()
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.transform = _face
	add_child(quad)


func _label(parent: Control, text: String, size: int, color: Color, pos: Vector2, width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_override("font", load("res://ui/fonts/JetBrainsMono-Bold.ttf"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if width > 0.0:
		l.custom_minimum_size = Vector2(width, 0)
		l.size = Vector2(width, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _rule(parent: Control, y: float) -> void:
	var r := ColorRect.new()
	r.color = AMBER_DIM
	r.position = Vector2(36, y)
	r.size = Vector2(SCREEN_PX.x - 72, 2)
	parent.add_child(r)


## Amber on black: the beacon's status, the message as sent, and the empty
## reply log.
func _screen_ui() -> Control:
	var ui := Control.new()
	ui.size = Vector2(SCREEN_PX)
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.022, 0.01)
	bg.size = Vector2(SCREEN_PX)
	ui.add_child(bg)
	var w := SCREEN_PX.x - 72.0
	_label(ui, "KESTREL // COMMS", 20, AMBER_DIM, Vector2(36, 24))
	_label(ui, "CH 16  DISTRESS", 20, AMBER_DIM, Vector2(SCREEN_PX.x - 226, 24))
	_label(ui, "EMERGENCY BEACON", 40, AMBER, Vector2(36, 56))
	_status = _label(ui, "● TRANSMITTING", 22, RED, Vector2(SCREEN_PX.x - 250, 70))
	_label(ui, "SENT %d DAYS AGO      REPEATS %s" % [SENT_DAYS, _thousands(SENT_DAYS * 24)], 20, AMBER_DIM, Vector2(36, 110))
	_rule(ui, 146)
	var lines := PackedStringArray()
	for line in TRANSMISSION:
		lines.append_array(_wrap("> " + String(line).to_upper(), 44, "  "))
	_label(ui, "\n".join(lines), 23, AMBER, Vector2(36, 164), w)
	_rule(ui, 330)
	_label(ui, "REPLIES RECEIVED: 0", 22, AMBER_DIM, Vector2(36, 348))
	_reply = _label(ui, "NO REPLY", 44, RED, Vector2(36, 384))
	_cursor = _label(ui, "_", 44, RED, Vector2(36 + 9 * 26.5, 384))
	return ui


## Word-wraps `text` to `cols` characters (the screen font is monospaced),
## indenting the follow-on lines.
func _wrap(text: String, cols: int, indent: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for word in text.split(" "):
		if cur != "" and cur.length() + 1 + word.length() > cols:
			out.append(cur)
			cur = indent + word
		else:
			cur = word if cur == "" else cur + " " + word
	if cur != "":
		out.append(cur)
	return out


func _thousands(n: int) -> String:
	var s := str(n)
	return s if s.length() <= 3 else s.substr(0, s.length() - 3) + "," + s.substr(s.length() - 3)


# ---------- reading it ----------

## The view moves in to the screen, holds while he reads, and moves back.
func interact(player: Node) -> void:
	_reading = true
	var pcam := get_viewport().get_camera_3d()
	if not _vp or not pcam:
		_done()
		return
	var face := global_transform * _face
	var target := face.origin
	var eye := target + face.basis.z * READ_DIST + Vector3(0, 0.03, 0)
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.near = 0.03
	get_tree().current_scene.add_child(_cam)
	var from := pcam.global_position
	var from_look := pcam.global_position - pcam.global_basis.z * 2.0
	_cam.global_position = from
	_cam.look_at(from_look)
	_cam.make_current()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var h := hud()
	if h:
		h.visible = false
	var blip := AudioStreamPlayer.new()
	blip.stream = load("res://audio/sfx/beep.ogg")
	blip.volume_db = -14.0
	add_child(blip)
	var place := func(k: float) -> void:
		_cam.global_position = from.lerp(eye, k)
		_cam.look_at(from_look.lerp(target, k))
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(place, 0.0, 1.0, 1.4)
	await tw.finished
	blip.play()
	await get_tree().create_timer(READ_SECS).timeout
	var back := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	back.tween_method(place, 1.0, 0.0, 1.1)
	await back.finished
	pcam.make_current()
	_cam.queue_free()
	_cam = null
	blip.queue_free()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	if h:
		h.visible = true
	_done()


func _done() -> void:
	Game.state().set_flag("beacon_checked")
	_reading = false
