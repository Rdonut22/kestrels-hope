class_name BikeTelemetry
extends RefCounted

## What a vehicle tells its dashboard (world/vehicles/dashboard/
## bike_dashboard.gd), filled in by the vehicle (hoverbike.gd telemetry()).
## A reading the vehicle has no system for stays "unknown" (NO_DATA, or
## false), and the dashboard shows it as dashes rather than a made-up
## number. Today the hoverbike reports speed and power only: it has no
## battery, damage, heat or weather systems yet.

const NO_DATA := -1.0

var powered := false          # engine on
var starting := false         # on, but not yet up and ready to drive
var speed_kmh := 0.0
var top_kmh := 72.0           # what a full speed bar means
var charge := NO_DATA         # 0..1
var charging := false
var range_km := NO_DATA
var condition := NO_DATA      # 0..1 (1 undamaged)
var overheating := false
var outside_c := NAN          # outside temperature, if a sensor reads it


func has_charge() -> bool:
	return charge >= 0.0


func has_range() -> bool:
	return range_km >= 0.0


func has_condition() -> bool:
	return condition >= 0.0
