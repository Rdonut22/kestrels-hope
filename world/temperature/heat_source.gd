class_name HeatSource
extends Node3D

## Something warm (world/temperature/temperature.gd): a campfire, a heater,
## a stove. Adds up to `degrees` to the air right beside it, falling off
## to nothing at `radius` metres. `lit` turns it on and off.

@export var degrees := 12.0
@export var radius := 4.0
@export var lit := true


func _enter_tree() -> void:
	add_to_group("heat_source")


func warmth_at(pos: Vector3) -> float:
	if not lit or not is_inside_tree():
		return 0.0
	var k := 1.0 - global_position.distance_to(pos) / maxf(radius, 0.01)
	return degrees * k * k if k > 0.0 else 0.0
