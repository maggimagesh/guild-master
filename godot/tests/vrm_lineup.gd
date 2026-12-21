extends Node3D
## Dev tool: every anime model side by side, playing one library clip (retarget check).
## godot --path godot res://tests/vrm_lineup.tscn -- out.png [clip] [seconds]
func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args := OS.get_cmdline_user_args()
	var clip: String = args[1] if args.size() > 1 else "Idle"
	Grade.environment(self)
	var lib := GuildCharacter.library()
	var files: Array = Array(DirAccess.get_files_at("res://assets/generated/vrm")).filter(func(f): return f.ends_with(".glb") and (args.size() < 4 or f.get_basename() in args[3].split(",")))
	for i in files.size():
		var m: Node3D = load("res://assets/generated/vrm/" + files[i]).instantiate()
		m.position = Vector3((i - (files.size() - 1) / 2.0) * 0.75, 0, 0)
		add_child(m)
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = NodePath("..")
		ap.add_animation_library("", lib)
		ap.play(clip)
		var l := Label3D.new()
		l.text = files[i].get_basename()
		l.pixel_size = 0.002
		l.position = Vector3(0, 1.85, 0)
		m.add_child(l)
	var cam := Camera3D.new()
	cam.fov = 32
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 1.3 * files.size() + 1.0), Vector3(0, 0.9, 0))
	await get_tree().create_timer(float(args[2]) if args.size() > 2 else 1.5).timeout
	get_viewport().get_texture().get_image().save_png(args[0])
	get_tree().quit()
