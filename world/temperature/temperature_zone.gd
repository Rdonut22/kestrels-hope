class_name TemperatureZone
extends Node3D

## A space with its own air (world/temperature/temperature.gd): a box in
## this node's frame. Sheltered from the wind by default. Its temperature
## either follows the air outside (offset_from_outside: a cold, unheated
## wreck) or is fixed; once it's heated (heated_flag set in GameState) it
## warms up to heated_celsius over warm_up_seconds, so whoever is inside
## thaws out gradually.

@export var size := Vector3(4, 3, 4)
@export var center := Vector3(0, 1.5, 0)
## Higher wins where zones overlap (a heated room inside a cold ship).
@export var priority := 0
## Fixed temperature, or follow the outside air plus an offset.
@export var follow_outside := true
@export var offset_from_outside := 3.5
@export var fixed_celsius := 20.0
## Share of the outdoor wind that gets in (0: none).
@export_range(0.0, 1.0) var wind_through := 0.05
## Heating: a GameState flag that turns it on ("" = never), and to what.
@export var heated_flag := ""
@export var heated_celsius := 19.5
@export var warm_up_seconds := 240.0

var _heat := -1.0   # 0 cold .. 1 fully heated


func _enter_tree() -> void:
	add_to_group("temperature_zone")


func contains(pos: Vector3) -> bool:
	var p := to_local(pos) - center
	return absf(p.x) <= size.x * 0.5 and absf(p.y) <= size.y * 0.5 and absf(p.z) <= size.z * 0.5


func heated() -> bool:
	return heated_flag != "" and Game.state().has_flag(heated_flag)


## How far the heating has got (0..1).
func warmth() -> float:
	return maxf(_heat, 0.0)


func celsius(outside_c: float) -> float:
	var base := outside_c + offset_from_outside if follow_outside else fixed_celsius
	return lerpf(base, heated_celsius, warmth())


func _process(delta: float) -> void:
	var on := heated()
	if _heat < 0.0:
		# Already heated when the scene starts (a loaded game): warm now.
		_heat = 1.0 if on else 0.0
		return
	_heat = move_toward(_heat, 1.0 if on else 0.0, delta / maxf(warm_up_seconds, 0.01))
