extends Node3D
## Dev tool: candidate weapon grips side by side.
## godot --path godot res://tests/grip_test.tscn -- out.png <cast id> <prop|bow> <bone> <state> "x,y,z;x,y,z;…"
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Grade.environment(self)
	var rots: Array = Array(a[5].split(";")).map(func(r): var v = r.split(","); return Vector3(float(v[0]), float(v[1]), float(v[2])))
	for i in rots.size():
		var c := GuildCharacter.new(Party.CAST[a[1]])
		c.position = Vector3((i - (rots.size() - 1) / 2.0) * 1.1, 0, 0)
		add_child(c)
		c.hold_node(Party.bow() if a[2] == "bow" else load(Party.PROPS + a[2] + ".gltf").instantiate(), a[3], rots[i])
		c.set_state(a[4], 0.0)
		var l := Label3D.new(); l.text = str(rots[i]); l.position = Vector3(c.position.x, 1.9, 0); l.font_size = 40; add_child(l)
	var cam := Camera3D.new(); add_child(cam); cam.look_at_from_position(Vector3(0.8, 1.3, 0.75 * rots.size() + 1.0), Vector3(0, 0.9, 0))
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(a[0])
	get_tree().quit()
