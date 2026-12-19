extends SceneTree
func _init() -> void:
	var root := Node3D.new()
	root.name = "Menu"
	root.set_script(load("res://menu.gd"))
	# Just the menu: menu.gd shows the title at once and loads its backdrop
	# (the crash site) in the background, so the game opens straight onto it.
	var ps := PackedScene.new()
	ps.pack(root)
	print("save ", ResourceSaver.save(ps, "res://menu.tscn"))
	quit()
