extends Node3D
## Dev tool: FPS of one piece in isolation. GUILD_PROBE = hall | chars | both
func _ready() -> void:
	if OS.get_environment("GUILD_NO_VSYNC") == "1": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Grade.environment(self)
	var what := OS.get_environment("GUILD_PROBE")
	if what in ["hall", "both"]: add_child(Hall.new())
	if what in ["chars", "both"]:
		for i in 4:
			var c := Party.make([Party.CAST["claude-a"], Party.CAST["claude-b"], Party.CAST["codex"], Party.MASTER][i])
			c.position = Vector3(i - 1.5, 0, -1)
			add_child(c)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(6.6, 2.7, 5.2), Vector3(-3.6, 1.9, -3.6))
	await get_tree().create_timer(4.0).timeout
	printerr("PROBE %s fps=%d" % [what, Engine.get_frames_per_second()])
	get_tree().quit()
