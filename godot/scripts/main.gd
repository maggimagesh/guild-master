extends Node3D
## Guild Master 3D client entry point.
##   godot --path godot                      live: follows the Guild server on 127.0.0.1:7420
##   godot --path godot -- --mock            replays the recorded sessions in ../sessions
##   ... -- --shots=hall@1,scout@6           saves docs/screens/<name>.png at those seconds, then quits
##   ... -- --cam=x,y,z,tx,ty,tz             camera position and target for the shots

var cam: Camera3D
var bus: EventBus
var raw: RawLog
var party: Party
var director: Director
var settings: Settings
var api: Api
var overlay: Control       # 2D layer over the game: HUD, bubbles, decision panels, toolbar (app.gd)
var mock := false
var shots: Array = []    # [[name, seconds, open_rawlog]]
var acts: Array = []     # [[action, seconds, text]]: press a UI button at a time (tests the real request path)
var clock := 0.0
var capture_done_at := -1.0
signal act(name: String, text: String)   # --act steps the app shell handles (form, board, chat)


func _ready() -> void:
	var cam_spec := [0.6, 2.6, 5.6, 0.0, 0.9, -2.4]
	for a in OS.get_cmdline_user_args():
		if a == "--mock": mock = true
		if a.begins_with("--shots="):
			for sh in a.trim_prefix("--shots=").split(","):
				var p := sh.split("@")
				shots.append([p[0], float(p[1]) if p.size() > 1 else 1.0, p[0].begins_with("rawlog")])
		if a.begins_with("--act="):
			for ac in a.trim_prefix("--act=").split(","):
				var head := ac.split(":", true, 1)
				var p := head[0].split("@")
				acts.append([p[0], float(p[1]), head[1] if head.size() > 1 else ""])
		if a.begins_with("--cam="):
			cam_spec = Array(a.trim_prefix("--cam=").split(",")).map(func(v): return float(v))
	mock = mock or OS.get_environment("GUILD_MOCK") == "1"
	# capture runs must not be throttled by a sleeping/locked display's vsync (it drops to ~1 fps)
	if shots.size() or "--fidelity" in OS.get_cmdline_user_args() or "--write-movie" in OS.get_cmdline_args() or OS.get_environment("GUILD_NO_VSYNC") == "1":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Grade.environment(self)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH   # the game is 3/4 of the window (or all of it): keep the designed width
	cam.fov = 66                            # = 40° vertical at 16:9
	add_child(cam)
	party = Party.new()
	add_child(party)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	overlay = Control.new()
	overlay.theme = GuildTheme.get_theme()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay)
	director = Director.new(party, cam, overlay)
	add_child(director)
	if Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--cam=")):
		director.cam_locked = true
		cam.look_at_from_position(Vector3(cam_spec[0], cam_spec[1], cam_spec[2]), Vector3(cam_spec[3], cam_spec[4], cam_spec[5]))
	settings = Settings.new()
	settings.capture = shots.size() > 0 or "--fidelity" in OS.get_cmdline_user_args() or "--write-movie" in OS.get_cmdline_args()
	add_child(settings)
	settings.attach((find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment)
	settings.changed.connect(func(t): director.ui.toast(t))
	bus = EventBus.new()
	add_child(bus)
	bus.event.connect(func(_e): settings.poke())
	bus.quest.connect(func(_q): settings.poke())
	bus.message.connect(func(_m): settings.poke())
	bus.connection.connect(director.on_connection)
	raw = RawLog.new()
	add_child(raw)
	bus.event.connect(_on_event)
	bus.quest.connect(director.on_quest)
	bus.message.connect(director.on_message)
	bus.permission.connect(director.on_permission)
	party.acted.connect(func(e, did): if did != "": raw.note("%s %s" % [Party.CAST[e.agent].name, did]))
	director.said.connect(raw.note)
	bus.connection.connect(func(st): raw.note("connection: " + st))
	if Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--bench")):
		_bench.call_deferred()
		return
	if mock:
		var dir := sessions_dir()
		var manifest: Array = JSON.parse_string(FileAccess.get_file_as_string(dir + "sessions.json"))
		manifest = manifest.filter(func(m): return FileAccess.file_exists(dir + m.file + ".events.jsonl"))
		if manifest.is_empty():   # recordings are made with tools/record_session.py (real LLM runs)
			print("MOCK: no recorded sessions in " + dir)
			director.ui.toast.call_deferred("MOCK: no recorded sessions yet (tools/record_session.py)")
		director.load_mock(manifest)
		if "--fidelity" in OS.get_cmdline_user_args(): _fidelity(manifest)
		for m in manifest: raw.add_raw_source(dir + m.file + ".raw.jsonl")
		var gap := 14.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--gap="): gap = float(a.trim_prefix("--gap="))
		bus.start_mock(manifest.map(func(m): return dir + m.file + ".events.jsonl"), gap)
		if "--video" in OS.get_cmdline_user_args():   # Movie Maker: stop 3 s after the last quest is back in the hall
			var shown := [0]
			director.result.connect(func(_ok, _s):
				shown[0] += 1
				if shown[0] == manifest.filter(func(m): return not m.has("follows")).size() + manifest.filter(func(m): return m.has("follows")).size():
					await get_tree().create_timer(9.0).timeout
					get_tree().quit())
	else:
		var h := OS.get_environment("GUILD_HOST") if OS.get_environment("GUILD_HOST") else "127.0.0.1"
		var pt := int(OS.get_environment("GUILD_PORT")) if OS.get_environment("GUILD_PORT") else 7420
		api = Api.new(h, pt)
		add_child(api)
		director.set_live(api)
		bus.start_live(h, pt)
		raw.start_live(h, pt)
		director.fetch_board()


## Fidelity test: every quest outcome the scene shows must equal the recorded run's real outcome
## (sessions.json "expected", checked by hand against the raw logs). Exits 0 on pass, 1 on mismatch/timeout.
func _fidelity(manifest: Array) -> void:
	var shown := []
	director.result.connect(func(ok, summary):
		var m: Dictionary = manifest[shown.size()]
		var got := "success" if ok else "failure"
		shown.append(got)
		print("FIDELITY %s: scene=%s expected=%s  (%s)" % [m.title, got, m.expected, summary.substr(0, 80).replace("\n", " ")])
		if shown.size() == manifest.size():
			var ok_all := range(manifest.size()).all(func(i): return shown[i] == manifest[i].expected)
			print("FIDELITY " + ("PASS" if ok_all else "FAIL"))
			get_tree().quit(0 if ok_all else 1))
	get_tree().create_timer(180.0).timeout.connect(func(): print("FIDELITY FAIL (timeout)"); get_tree().quit(1))


## --bench: each location × each quality preset for 4 s at the window resolution, vsync off, no idle cap.
## Prints and writes docs/perf.md (average fps and the slowest frame).
func _bench() -> void:
	settings.capture = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rows := ["| quality | location | avg fps | slowest frame |", "|---|---|---|---|"]
	var d := director
	for q in Settings.ORDER:
		settings.quality = q
		settings.apply()
		for loc in ["hall", "field", "hospital"]:
			if not Array(OS.get_cmdline_user_args()).any(func(a): return a == "--bench" or a == "--bench=" + loc): continue   # --bench=field: one location
			match loc:
				"hall":
					d.party.enter(d.hall)
					d.shoot_hall()
				"field":
					d.party.enter(d.field)
					d.monster = Monster.new("Benchmark", 1.4)
					d.monster.position = Field.MONSTER + Director.FIELD_AT
					d.add_child(d.monster)
					d.shoot_field()
				"hospital":
					d.party.enter(d.hospital)
					d.shoot_hospital()
			for id in d.party.members: d.party.members[id].set_state("walk" if loc == "field" else d.party.rest_state())
			await get_tree().create_timer(1.0).timeout   # settle (shader compiles, streaming)
			var times: Array[float] = []
			var t0 := Time.get_ticks_usec()
			while Time.get_ticks_usec() - t0 < 4_000_000:
				var f0 := Time.get_ticks_usec()
				await get_tree().process_frame
				times.append((Time.get_ticks_usec() - f0) / 1000.0)
			var avg := 1000.0 * times.size() / ((Time.get_ticks_usec() - t0) / 1000.0)
			var worst: float = times.max()
			rows.append("| %s | %s | %.0f | %.1f ms |" % [q, loc, avg, worst])
			printerr("BENCH %-6s %-8s avg %.0f fps  slowest %.1f ms" % [q, loc, avg, worst])
			if d.monster:
				d.monster.queue_free()
				d.monster = null
	var size := get_viewport().get_visible_rect().size
	var gpu := RenderingServer.get_video_adapter_name()
	var md := "# Performance\n\nMeasured by `godot --path godot -- --bench` at %dx%d on %s (vsync off, nothing else running).\nTarget: 60 fps at 1080p.\n\n%s\n" % [size.x, size.y, gpu, "\n".join(rows)]
	var f := FileAccess.open(ProjectSettings.globalize_path("res://") + "../docs/perf.md", FileAccess.WRITE)
	f.store_string(md)
	f.close()
	get_tree().quit()


## Recorded sessions: ../sessions next to the project (editor / dev), or sessions/ next to an exported binary.
static func sessions_dir() -> String:
	var dev := ProjectSettings.globalize_path("res://").path_join("../sessions/")
	if not OS.has_feature("template") and DirAccess.dir_exists_absolute(dev): return dev
	return OS.get_executable_path().get_base_dir().path_join("sessions/")


func _on_event(e: Dictionary) -> void:
	raw.log_event(e)
	director.on_event(e)


func _process(dt: float) -> void:
	clock += dt
	Clock.t += dt
	if OS.get_environment("GUILD_FPS_LOG") == "1" and int(clock * 10) % 20 == 0 and int((clock - dt) * 10) % 20 != 0:
		printerr("[fps] %d  clock %.1f  frame %.0f ms" % [Engine.get_frames_per_second(), clock, dt * 1000])
	# a scripted step runs at its time, once the panel it answers is really open (tests the real request path)
	var needs := {"answer": "question", "instruct": "report", "approve": "approval", "reject": "approval", "allow": "permission"}
	if acts.size() and clock >= acts[0][1] and director.ui.gate == needs.get(acts[0][0], director.ui.gate):
		var ac: Array = acts.pop_front()
		var ui := director.ui
		match ac[0]:
			"answer": ui.answered.emit(ac[2], "all")
			"instruct": ui.instruction.emit(ac[2], "all")
			"approve": ui.approved.emit()
			"reject": ui.rejected.emit(ac[2])
			"allow": ui.permitted.emit(true)
			"post": api.post("/api/quests", {"title": ac[2], "body": "Scripted test quest.", "party": ["claude-a", "claude-b"],
				"repo": OS.get_environment("GUILD_REPO")})
			_: act.emit(ac[0], ac[2])
		raw.note("test action: " + ac[0])
	var t := Clock.t
	for l: OmniLight3D in get_tree().get_nodes_in_group("torches"):
		l.light_energy = 1.1 + 0.12 * sin(t * 9.0 + l.position.z * 3.0) + 0.08 * sin(t * 23.0 + l.position.x)
	if shots.size():
		var sh: Array = shots[0]
		if sh[2] and not raw.open and clock > sh[1] - 0.5: raw.toggle()
		if clock >= sh[1]:
			var dir := ProjectSettings.globalize_path("res://").path_join("../docs/screens")
			DirAccess.make_dir_recursive_absolute(dir)
			get_tree().root.get_texture().get_image().save_png(dir.path_join(sh[0] + ".png"))   # whole window: game + chat
			shots.pop_front()
			if raw.open and (shots.is_empty() or not shots[0][2]): raw.toggle()
			if shots.is_empty() and acts.is_empty(): get_tree().quit()
	elif acts.is_empty() and capture_done_at < 0.0 and "--shots" in " ".join(OS.get_cmdline_user_args()):
		capture_done_at = clock   # last scripted action ran after the last shot: give its request a moment
	if capture_done_at >= 0.0 and clock > capture_done_at + 3.0: get_tree().quit()
