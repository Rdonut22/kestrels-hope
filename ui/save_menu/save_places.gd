class_name SavePlaces
extends RefCounted

## The places a save is named after, with the picture and icon its card shows
## on the save/load screen (ui/save_menu/save_screen.gd).
##
## A save is named after the first place whose area Gana is in: any of the
## place's `scenes` (the whole scene) or, in `near_scenes`, within `radius`
## metres of `centre`. To add a place, add an entry and a picture (any size;
## the card crops it to a wide strip, keeping the middle) in places/.

##
## The pictures are from the user's menu asset sheet. old_city_ruins.png
## and river_stacks.png are there for places not in the game yet.
const PLACES := [
	{
		"id": "greenhouse",
		"name": "The Greenhouse",
		"icon": "compass",
		"image": "res://ui/save_menu/places/greenhouse.png",
		# Its glass dome in the forest east of the wreck (world/ambient_music.gd).
		"near_scenes": ["res://crash_site.tscn"],
		"centre": Vector3(455.0, 0, 14.5),
		"radius": 26.0,
	},
	{
		"id": "kestrel",
		"name": "The Kestrel",
		"icon": "ship",
		"image": "res://ui/save_menu/places/kestrel.webp",
		# Aboard (the opening, in flight) ...
		"scenes": ["res://main.tscn"],
		# ... and the ground round the wreck (the ship sits at the origin).
		"near_scenes": ["res://crash_site.tscn"],
		"centre": Vector3(0, 0, 0),
		"radius": 70.0,
	},
	{
		"id": "great_ring",
		"name": "The Great Ring",
		"icon": "compass",
		"image": "res://ui/save_menu/places/great_ring.png",
		# Round the ring (RING_POS in tools/build_scenes.gd, 40 m across).
		"near_scenes": ["res://crash_site.tscn"],
		"centre": Vector3(132, 0, -16),
		"radius": 60.0,
	},
]

## Anywhere no place covers yet.
const ELSEWHERE := {"id": "uncharted", "name": "Uncharted", "icon": "compass", "image": ""}


## The place for a spot in a scene.
static func at(scene_path: String, pos: Vector3) -> Dictionary:
	for p: Dictionary in PLACES:
		if scene_path in p.get("scenes", []):
			return p
		if scene_path in p.get("near_scenes", []) \
				and Vector2(pos.x, pos.z).distance_to(Vector2(p["centre"].x, p["centre"].z)) <= float(p["radius"]):
			return p
	return ELSEWHERE


## The place with this id (ELSEWHERE if none).
static func by_id(id: String) -> Dictionary:
	for p: Dictionary in PLACES:
		if p["id"] == id:
			return p
	return ELSEWHERE
