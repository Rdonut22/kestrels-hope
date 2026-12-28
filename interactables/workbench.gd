extends Interactable

## Engineering workbench. While Meki lies dead on it, using it starts his
## repair (interactables/meki_repair): Gana scans him, opens him up and
## changes the blown fuse by hand. The scanner that does it hangs over the
## bench all the time. Leaving keeps your progress.

const REPAIR := "res://interactables/meki_repair/meki_repair.tscn"
## Where Meki sits, on the bench model's work mat (the model's own units,
## x along the bench, z towards Gana), and where the scanner hangs over it.
const MAT := Vector3(0.05, -0.0912, -0.012)
const SCANNER_UP := 0.545

## Shown once Meki is fixed (or on the crashed ship).
@export var message := "Tools, scraps and a half-built nav sensor. Meki's old cradle."

var repair: MekiRepair


func _ready() -> void:
	_build.call_deferred()


## The repair's frame on the bench, and the scanner over it.
func _build() -> void:
	var ship := get_parent().get_parent() if get_parent() else null
	var model: Node3D = ship.get_node_or_null("RepairBench/Model") as Node3D if ship else null
	if model == null:
		return
	repair = (load(REPAIR) as PackedScene).instantiate() as MekiRepair
	add_child(repair)
	repair.global_transform = Transform3D(model.global_basis.orthonormalized(), model.to_global(MAT))
	var s := BenchScanner.new()
	repair.add_child(s)
	s.position = Vector3(0, SCANNER_UP, -0.02)
	repair.scanner = s


func _meki() -> Node:
	return get_tree().get_first_node_in_group("meki")


func _repairing() -> bool:
	var meki := _meki()
	if meki == null or Game.state().meki_online or not meki.get("dead"):
		return false
	# On the bench, not lying where the crash threw him.
	return not Game.state().has_flag("meki_down") or Game.state().has_flag("meki_on_bench")


func get_prompt() -> String:
	if not _repairing():
		return "Workbench"
	return "Repair Meki" if Game.state().has_flag("meki_scanned") else "Scan"


## Meki himself lights up while he's waiting on the bench.
func _targets() -> Array[Node]:
	if _repairing():
		var out: Array[Node] = [_meki().call("body")]
		return out
	return super()


func set_highlighted(on: bool, usable := true) -> void:
	key_word = get_prompt() if _repairing() else ""
	if on and _outlined != _repairing():
		_outlined = _repairing()
		for o in _outlines:
			if is_instance_valid(o):
				o.queue_free()
		_outlines.clear()
	super(on, usable)

var _outlined := false


func interact(_player: Node) -> void:
	# No repairs through the opening (GameState.opening_locked).
	if Game.state().opening_locked():
		hud().show_message("Can't start repairs yet", 1.8)
		return
	if not _repairing() or repair == null:
		hud().show_message(message)
		return
	if repair.is_open:
		return
	hud().message_label.modulate.a = 0.0
	hud().set_prompt("")
	set_highlighted(false)
	repair.open(_meki() as Node3D)
