extends Node3D
## Dev tool: the four characters side by side, like static/art's sprite sheet. Saves docs/screens/lineup.png.
func _ready() -> void:
	Grade.environment(self)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	ground.mesh = pm
	ground.material_override = Toon.material(Color(0.2, 0.17, 0.2), null, false, Color(0, 0, 0, 0))
	add_child(ground)
	var specs := [Party.CAST["claude-a"], Party.CAST["claude-b"], Party.CAST["codex"], Party.MASTER]
	var party := Party.new()   # for bow()
	for i in specs.size():
		var c := Party.make(specs[i])
		c.position = Vector3((i - 1.5) * 1.15, 0, 0)
		add_child(c)
		if specs[i].has("weapon"):
			var w: Array = specs[i].weapon
			c.hold_node(Party.bow() if w[0] == "bow" else load(Party.PROPS + w[0] + ".gltf").instantiate(), w[1], w[2])
		c.set_state("idle", 0.0)
	party.free()
	var cam := Camera3D.new()
	cam.fov = 30
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.1, 5.0), Vector3(0, 0.9, 0))
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://") + "../docs/screens/lineup.png")
	get_tree().quit()
