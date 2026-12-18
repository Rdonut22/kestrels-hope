class_name Temperature
extends RefCounted

## The air temperature anywhere in the world, for anything that feels it
## (Gana: character/cold/body_temperature.gd). Built from, in order:
##
##   climate    by the time of day (world/day_night.gd): DAY_C in the
##              afternoon, NIGHT_C before dawn. No clock (the ship in
##              space): INDOOR_C.
##   weather    nodes in the group "weather" with outdoor_air(climate_c)
##              -> [celsius, wind]: the storm (world/storm/storm.gd).
##   zones      the TemperatureZone containing the spot with the highest
##              priority (world/temperature/temperature_zone.gd): a ship's
##              cabin, a heated room, a cave.
##   heat       every HeatSource near it (world/temperature/heat_source.gd):
##              campfires, heaters, a stove.
##
## Future regions can join as more zones or weather nodes; nothing here
## knows about any one place.

const DAY_C := 19.0
const NIGHT_C := 9.0
const INDOOR_C := 20.0
## A light breeze outdoors when there's no weather to say otherwise (m/s).
const BREEZE := Vector3(0.8, 0.0, 0.3)


## {"celsius": float, "wind": Vector3 (m/s, world), "sheltered": bool}
static func air_at(tree: SceneTree, pos: Vector3) -> Dictionary:
	var clock := tree.get_first_node_in_group("day_night")
	var c := INDOOR_C
	var wind := Vector3.ZERO
	if clock:
		c = climate(float(clock.get("hour")))
		wind = BREEZE
	for w in tree.get_nodes_in_group("weather"):
		if w.has_method("outdoor_air"):
			var r: Array = w.call("outdoor_air", c)
			c = float(r[0])
			wind = r[1]
	var zone: Node = null
	for z in tree.get_nodes_in_group("temperature_zone"):
		if z.call("contains", pos) and (zone == null or int(z.get("priority")) > int(zone.get("priority"))):
			zone = z
	var sheltered := false
	if zone:
		c = float(zone.call("celsius", c))
		var through: float = zone.get("wind_through")
		wind *= through
		sheltered = through < 0.5
	for h in tree.get_nodes_in_group("heat_source"):
		c += float(h.call("warmth_at", pos))
	return {"celsius": c, "wind": wind, "sheltered": sheltered}


## The open-air temperature for the hour: coldest just before dawn,
## warmest mid-afternoon.
static func climate(hour: float) -> float:
	var k := 0.5 - 0.5 * cos((fposmod(hour - 5.0, 24.0)) / 24.0 * TAU)
	# Warmest about 15:00: skew the curve towards the afternoon.
	k = pow(k, 0.8)
	return lerpf(NIGHT_C, DAY_C, k)
