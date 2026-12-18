class_name BodyTemperature
extends Node

## How cold Gana feels (character/cold/cold_body.gd reads it). Samples the
## air where he stands (world/temperature/temperature.gd) a few times a
## second; the wind makes it feel colder outdoors. His body follows slowly:
## he chills over half a minute or so and takes longer to warm up again, so
## stepping inside or the heating coming on relaxes him gradually.
##
##   level()   0 comfortable .. 1 freezing (continuous, for blending)
##   state()   FREEZING, COLD, COOL or COMFORTABLE, by the thresholds
##   breath()  0..1, how visible his breath is (from the air itself: it
##             condenses in cold air, however warm he feels)

enum State { COMFORTABLE, COOL, COLD, FREEZING }

@export_group("Thresholds (felt °C)")
@export var freezing_below := 3.0
@export var cold_below := 8.0
@export var cool_below := 13.0
## At or above this he's fully comfortable.
@export var comfortable_at := 16.0
@export_group("Breath condensation (air °C)")
## Breath starts to show below this, and is at its thickest below breath_full_below.
@export var breath_visible_below := 11.0
@export var breath_full_below := 3.0
@export_group("Body")
## Degrees colder it feels per m/s of wind, outdoors.
@export var wind_chill := 0.45
## Seconds to chill right through, and to warm right up again.
@export var chill_seconds := 30.0
@export var warm_seconds := 75.0

var _level := -1.0
var _air := 20.0
var _felt := 20.0
var _wind := Vector3.ZERO
var _sheltered := true
var _breath := 0.0
var _sample_in := 0.0


## Where to measure: the parent's position (the character), at head height.
func _where() -> Vector3:
	var p := get_parent() as Node3D
	return (p.global_position if p else Vector3.ZERO) + Vector3(0, 1.5, 0)


func level() -> float:
	return maxf(_level, 0.0)


func air() -> float:
	return _air


func felt() -> float:
	return _felt


func wind() -> Vector3:
	return _wind


func sheltered() -> bool:
	return _sheltered


func breath() -> float:
	return _breath


func state() -> State:
	# The felt temperature his body has settled to.
	var t := lerpf(comfortable_at, freezing_below - 3.0, level())
	if t < freezing_below:
		return State.FREEZING
	if t < cold_below:
		return State.COLD
	if t < cool_below:
		return State.COOL
	return State.COMFORTABLE


## Where a felt temperature sits on the 0..1 scale.
func level_for(felt_c: float) -> float:
	return clampf(inverse_lerp(comfortable_at, freezing_below - 3.0, felt_c), 0.0, 1.0)


func _process(delta: float) -> void:
	_sample_in -= delta
	if _sample_in <= 0.0 or _level < 0.0:
		_sample_in = 0.2
		var a := Temperature.air_at(get_tree(), _where())
		_air = a["celsius"]
		_wind = a["wind"]
		_sheltered = a["sheltered"]
		_felt = _air - (0.0 if _sheltered else _wind.length() * wind_chill)
	var aim := level_for(_felt)
	if _level < 0.0:
		_level = aim
	else:
		var secs := chill_seconds if aim > _level else warm_seconds
		_level = move_toward(_level, aim, delta / maxf(secs, 0.01))
	var b := clampf(inverse_lerp(breath_visible_below, breath_full_below, _air), 0.0, 1.0)
	_breath = move_toward(_breath, b, delta / 4.0)
