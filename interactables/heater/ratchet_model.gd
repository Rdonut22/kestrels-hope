class_name RatchetModel
extends Node3D

## Gana's ratchet: a 3/8" drive teardrop ratchet in polished chrome, built
## to real size in metres. A round head with its reversing lever and
## quick-release button on top and the square drive underneath, a neck
## flowing into the handle, a knurled grip, and a hang hole at the end.
## With `socket`, a 12 mm deep socket sits on the drive (it fits the
## heater panel's terminal nuts).
##
## Coordinates: the head's centre is the origin; its axis is +Z (the drive
## points -Z); the handle runs down -Y. 20 cm long, 37 mm across the head.

@export var socket := false

const HEAD_R := 0.0185
const HEAD_T := 0.0135
const LENGTH := 0.2
## The hang hole's centre (for hanging it on a pegboard hook).
const HOLE := Vector3(0, -0.188, 0)
## The socket's open end, below the head (for fitting it on a nut).
const SOCKET_TIP := -0.058

var _built := false


func _ready() -> void:
	if not _built:
		build()


func build() -> void:
	_built = true
	var chrome := Hardware.metal("chrome")
	var grip := Hardware.metal("chrome")
	# The knurled grip: v from the head end (0) of the handle loft to its end.
	grip.set_shader_parameter("knurl_band", Vector2(0.56, 0.93))
	grip.set_shader_parameter("knurl_density", 26.0)
	grip.set_shader_parameter("grime", 0.25)
	var oxide := Hardware.metal("oxide")
	var satin := Hardware.metal("satin")
	_add("Head", _head(), chrome)
	_add("Handle", _handle(), grip)
	_add("HangEye", _eye(), chrome)
	_add("Lever", _lever(), satin)
	_add("Button", _button(), chrome)
	_add("Drive", _drive(), oxide)
	if socket:
		_add("Socket", _socket(), Hardware.metal("chrome"))


func _add(nm: String, mesh: Hardware.Mesher, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh.commit(mat)
	add_child(mi)


## The head: a thick disc with well-rounded edges, slightly domed on top.
func _head() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var t := HEAD_T * 0.5
	var r := HEAD_R
	var b := 0.0042
	var prof := [Vector2(0.0, t + 0.0006)]
	for k in 5:
		prof.append(Vector2(r * (0.2 + 0.12 * k), t + 0.0006 * (1.0 - 0.25 * k)))
	for k in 7:
		var a := PI * 0.5 * (1.0 - k / 6.0)
		prof.append(Vector2(r - b + cos(a) * b, t - b + sin(a) * b))
	for k in 7:
		var a := -PI * 0.5 * k / 6.0
		prof.append(Vector2(r - b + cos(a) * b, -t + b + sin(a) * b))
	prof.append(Vector2(r * 0.6, -t))
	prof.append(Vector2(0.0, -t))
	Hardware.lathe(m, prof, 56)
	return m


## Neck and handle: from inside the head out to the hang eye, a rounded
## bar that narrows at the neck and swells into the grip.
func _handle() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var pts := []
	var half := []
	# (y, half width, half thickness)
	var spec := [
		[-0.004, 0.0002, 0.0002], [-0.0045, 0.0105, 0.0052], [-0.008, 0.0122, 0.0058],
		[-0.018, 0.0105, 0.0055], [-0.028, 0.0082, 0.005], [-0.04, 0.0072, 0.0048],
		[-0.06, 0.0072, 0.0048], [-0.085, 0.0078, 0.005], [-0.11, 0.0088, 0.0058],
		[-0.125, 0.0094, 0.0062], [-0.15, 0.0096, 0.0063], [-0.168, 0.0094, 0.0062],
		[-0.176, 0.0088, 0.0055], [-0.18, 0.0075, 0.0047], [-0.1815, 0.0002, 0.0002]]
	for s in spec:
		pts.append(Vector3(0, s[0], 0))
		half.append(Vector2(s[1], s[2]))
	Hardware.loft(m, pts, half, Vector3.RIGHT, Vector3.BACK, 32)
	return m


## The hang eye at the handle's end: a rounded ring, the hole through it.
func _eye() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var inner := 0.0045
	var outer := 0.0094
	var t := 0.0046
	var e := 0.0019
	var prof := [Vector2(inner + e, t)]
	for k in range(1, 6):
		var a := PI * 0.5 * (1.0 - k / 5.0)
		prof.append(Vector2(outer - e + cos(a) * e, t - e + sin(a) * e))
	for k in range(0, 6):
		var a := -PI * 0.5 * k / 5.0
		prof.append(Vector2(outer - e + cos(a) * e, -t + e + sin(a) * e))
	for k in range(1, 6):
		var a := -PI * 0.5 - PI * 0.5 * k / 5.0
		prof.append(Vector2(inner + e + cos(a) * e, -t + e + sin(a) * e))
	for k in range(1, 6):
		var a := PI - PI * 0.5 * k / 5.0
		prof.append(Vector2(inner + e + cos(a) * e, t - e + sin(a) * e))
	Hardware.lathe(m, prof, 40, Transform3D(Basis.IDENTITY, HOLE))
	return m


## The reversing lever: a curved thumb paddle on top, at the neck side.
func _lever() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var z := HEAD_T * 0.5 + 0.0005
	var pts := []
	var half := []
	var spec := [[-0.0215, 0.0002, 0.0002], [-0.021, 0.0042, 0.0016], [-0.016, 0.0052, 0.0019],
		[-0.009, 0.0046, 0.0017], [-0.0035, 0.0032, 0.0014], [-0.003, 0.0002, 0.0002]]
	for s in spec:
		pts.append(Vector3(0, s[0] + 0.004, z + 0.0012))
		half.append(Vector2(s[1], s[2]))
	Hardware.loft(m, pts, half, Vector3.RIGHT, Vector3.BACK, 20)
	# Turned a little off the handle's line: it's set to tighten.
	var rot := Basis(Vector3.BACK, 0.35)
	for i in m.v.size():
		m.v[i] = rot * m.v[i]
		m.n[i] = rot * m.n[i]
	return m


## The quick-release button: a domed cap in a turned collar.
func _button() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var z := HEAD_T * 0.5 + 0.0006
	var prof := [Vector2(0.0, z + 0.0021), Vector2(0.0018, z + 0.0019), Vector2(0.0032, z + 0.0012),
		Vector2(0.0039, z + 0.0004), Vector2(0.0039, z + 0.0004), Vector2(0.0039, z - 0.0006)]
	Hardware.lathe(m, prof, 32)
	var collar := [Vector2(0.0041, z + 0.0006), Vector2(0.0056, z + 0.0006), Vector2(0.0062, z + 0.0001),
		Vector2(0.0064, z - 0.0008)]
	Hardware.lathe(m, collar, 40)
	return m


## The square drive (3/8", 9.5 mm) under the head, its detent ball.
func _drive() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var z0 := -HEAD_T * 0.5 + 0.0003
	var pts := [Vector3(0, 0, z0 + 0.0004), Vector3(0, 0, z0), Vector3(0, 0, z0 - 0.0085), Vector3(0, 0, z0 - 0.0102), Vector3(0, 0, z0 - 0.0104)]
	var half := [Vector2(0.0058, 0.0058), Vector2(0.0058, 0.0058), Vector2(0.00475, 0.00475), Vector2(0.0042, 0.0042), Vector2(0.0001, 0.0001)]
	Hardware.loft(m, pts, half, Vector3.RIGHT, Vector3.UP, 32, 9.0)
	# Its round base boss.
	var boss := [Vector2(0.0, z0 + 0.0008), Vector2(0.0078, z0 + 0.0008), Vector2(0.0078, z0 + 0.0008), Vector2(0.0078, z0 - 0.0006),
		Vector2(0.0078, z0 - 0.0006), Vector2(0.006, z0 - 0.0006)]
	Hardware.lathe(m, boss, 40)
	return m


## A 12 mm, 6-point, 3/8" deep socket on the drive: turned body with a
## knurled band, the hex mouth at its tip.
func _socket() -> Hardware.Mesher:
	var m := Hardware.Mesher.new()
	var top := -HEAD_T * 0.5 - 0.001
	var tip := SOCKET_TIP
	var r := 0.0087
	var prof := [Vector2(0.0, top), Vector2(0.0084, top), Vector2(0.0084, top), Vector2(0.0089, top - 0.0006),
		Vector2(0.0089, top - 0.0006), Vector2(0.0089, top - 0.012), Vector2(0.0083, top - 0.0135),
		Vector2(0.0083, top - 0.0135), Vector2(0.0083, tip + 0.012), Vector2(r, tip + 0.0105),
		Vector2(r, tip + 0.0105), Vector2(r, tip + 0.0009), Vector2(r - 0.0009, tip),
		Vector2(r - 0.0009, tip), Vector2(0.0073, tip)]
	Hardware.lathe(m, prof, 48)
	# The hex mouth: a dark bore you only see when it's off the nut.
	var ap := 0.0061
	for side in 6:
		var phi := side * PI / 3.0
		var nrm := -Vector3(cos(phi), sin(phi), 0)
		var a0 := phi - PI / 6.0
		var a1 := phi + PI / 6.0
		var c0 := Vector3(cos(a0), sin(a0), 0) * (ap / COS30_)
		var c1 := Vector3(cos(a1), sin(a1), 0) * (ap / COS30_)
		var d := Vector3(0, 0, 0.022)
		m.tri(c0 + Vector3(0, 0, tip), c1 + Vector3(0, 0, tip), c1 + Vector3(0, 0, tip) + d, nrm, nrm, nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, nrm)
		m.tri(c0 + Vector3(0, 0, tip), c1 + Vector3(0, 0, tip) + d, c0 + Vector3(0, 0, tip) + d, nrm, nrm, nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, nrm)
		# The tip face between the hex and the round lip.
		var o0 := Vector3(cos(a0), sin(a0), 0) * 0.0073 + Vector3(0, 0, tip)
		var o1 := Vector3(cos(a1), sin(a1), 0) * 0.0073 + Vector3(0, 0, tip)
		var dn := Vector3(0, 0, -1)
		m.tri(c0 + Vector3(0, 0, tip), o0, o1, dn, dn, dn, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, dn)
		m.tri(c0 + Vector3(0, 0, tip), o1, c1 + Vector3(0, 0, tip), dn, dn, dn, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, dn)
	return m


const COS30_ := 0.8660254
