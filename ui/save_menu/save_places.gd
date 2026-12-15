class_name SavePlaces
extends RefCounted

## The places a save is named after, with the picture and icon its card shows
## on the save/load screen (ui/save_menu/save_screen.gd).
##
## A save is named after the first place whose area Gana is in: any of the
## place's `scenes` (the whole scene) or, in `near_scenes`, within `radius`
## metres of `centre`. To add a place, add an entry and a picture (any size;
## the card crops it to a wide strip, keeping the middle) in places/.

const PLACES := [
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
