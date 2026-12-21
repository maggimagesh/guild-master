class_name Director extends Node3D
## Quest lifecycle and locations. Everything here is triggered by a real signal:
##   quest begins  : live quest state in_progress / MOCK: a recorded session's first event
##   monster HP    : plan events (done/total) or the Guild's steps_done/steps_total; otherwise unknown
##   victory       : live quest state awaiting_approval/approved / MOCK: the recording's end event = success
##   failure       : live quest state failed / MOCK: end event = failure / stream ended without a result
## Events that arrive during a location change are held and replayed in order once the party has arrived.

const FIELD_AT := Vector3(300, 0, 0)

var hall: Hall
var field: Field
var party: Party
var cam: Camera3D
var fade: ColorRect
var hud: Label
var monster: Monster
var quest := {}            # active quest: {id, title, party, started}
var phase := "hall"        # hall | sortie | field | outcome | return
var held: Array = []       # events waiting for the party to arrive
var mock_titles := {}      # MOCK: agent -> quest title (sessions/sessions.json)
var last_test := {}        # agent -> "pass"/"fail" (for the outcome rule)
var last_error := ""
var last_test_line := ""   # the real test summary line, e.g. "0 passed, 1 failed · exit 1"
var last_chat := {}        # agent -> its last message (its own words for the report)
var doing := {}            # agent -> last real beat (HUD)
var board := {}            # quest id -> {id, title, state} shown on the hall's quest board
var cam_locked := false    # --cam given: keep the inspection camera, no cuts
signal said(text: String)  # scene notes for the Raw Log
signal result(success: bool, summary: String)   # what the scene showed as the quest outcome (fidelity test)


func _init(p: Party, c: Camera3D) -> void:
	party = p
	cam = c


func _ready() -> void:
	hall = Hall.new()
	add_child(hall)
	field = Field.new()
	field.position = FIELD_AT
	add_child(field)
	field.build_graph()
	party.enter(hall)
	party.struck.connect(func(_id): if monster: monster.hit())
	party.tested.connect(_on_tested)
	party.acted.connect(func(e, did): if did != "": doing[e.agent] = did)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0.96, 0.95, 1.0, 0.0)   # anime white-out transition
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	hud = Label.new()
	hud.position = Vector2(24, 18)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_color", Color(1, 0.98, 0.92))
	hud.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.14))
	hud.add_theme_constant_override("outline_size", 8)
	layer.add_child(hud)
	shoot_hall()


func shoot_hall() -> void:
	if cam_locked: return
	cam.look_at_from_position(Vector3(0.6, 2.6, 5.6), Vector3(0.0, 0.9, -2.4))


func shoot_field() -> void:
	if cam_locked: return
	cam.look_at_from_position(FIELD_AT + Vector3(3.2, 2.4, 5.2), FIELD_AT + Vector3(-0.3, 0.9, -2.2))


## MOCK: map each recorded session's agent to its quest title.
func load_mock(manifest: Array) -> void:
	for m in manifest:
		mock_titles[m.agent] = m.title
		board["mock-" + m.agent] = {"id": "mock-" + m.agent, "title": m.title, "state": "posted", "order": board.size()}
	_board()


func fetch_board(h: String, p: int) -> void:   # live: real quests from GET /api/quests
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_r, code, _hd, body):
		if code == 200:
			for q in JSON.parse_string(body.get_string_from_utf8()):
				board[q.id] = {"id": q.id, "title": q.title, "state": q.state, "order": -int(q.id)}
			_board())
	req.request("http://%s:%d/api/quests" % [h, p])


func _board() -> void:
	var list := board.values()
	list.sort_custom(func(a, b): return a.order < b.order)
	hall.set_quests(list)


func _mark(id, state: String) -> void:
	if board.has(id):
		board[id].state = state
		_board()


func on_event(e: Dictionary) -> void:
	var id: String = e.get("agent", "")
	if phase in ["sortie", "outcome", "return"]:
		held.append(e)
		return
	if phase == "hall" and quest.is_empty() and mock_titles.has(id) and e.type == "start":
		begin({"id": "mock-" + id, "title": mock_titles[id], "party": [id]})
		held.append(e)
		return
	if e.type == "plan" and monster:
		monster.set_hp(int(e.get("total", -1)), int(e.get("done", 0)))
	if e.type in ["warning", "end"] and e.status in ["fail", "failure"]:
		last_error = e.summary
	if e.type == "test" and e.status in ["pass", "fail"]:
		last_test[id] = e.status   # from RECEIVED events: the outcome must not depend on animation timing
		last_test_line = "%s: %s" % [e.get("target", "tests"), e.summary]
	if e.type == "chat":
		last_chat[id] = e.summary
	party.push(e)
	if e.type == "end" and mock_titles.has(id) and quest.get("id", "") == "mock-" + id:
		outcome(e.status == "success", e.summary)   # MOCK: the recording is one complete task run


## The failure report, from real signals only: last failing test, last error, and the agents' own last words.
func report() -> String:
	var parts := []
	if last_test_line != "": parts.append("Last test run — " + last_test_line)
	if last_error != "" and not last_error.begins_with("turn."): parts.append("Error — " + last_error)
	for id in quest.get("party", []):
		if last_chat.has(id): parts.append("%s said: %s" % [Party.CAST[id].name, last_chat[id]])
	return "\n".join(parts) if parts.size() else "No error details were reported."


## Live quest updates from the backend.
func on_quest(q: Dictionary) -> void:
	var st: String = q.get("state", "")
	board[q.id] = {"id": q.id, "title": q.get("title", ""), "state": st, "order": -int(q.id)}
	_board()
	if st == "in_progress" and quest.is_empty() and phase == "hall":
		begin({"id": q.id, "title": q.title, "party": q.get("party", [])})
	if quest.get("id") == q.get("id"):
		if monster and int(q.get("steps_total", 0)) > 0:
			monster.set_hp(int(q.steps_total), int(q.get("steps_done", 0)))
		if st in ["awaiting_approval", "approved"]:
			outcome(true, "All party members reported done. " + ("Approved." if st == "approved" else "Awaiting your approval."))
		elif st in ["failed", "rejected"]:
			outcome(false, last_error if last_error != "" else "Quest " + st)


func begin(q: Dictionary) -> void:
	quest = q
	quest.started = Clock.t
	last_test = {}
	last_error = ""
	last_test_line = ""
	last_chat = {}
	doing = {}
	phase = "sortie"
	if str(q.id).begins_with("mock-"): _mark(q.id, "in_progress")
	said.emit("Quest begins: " + q.title)
	for id in q.party:
		party.members[id].walk_to(party.route(party.members[id].position, Hall.DOOR, id), "idle", PI / 2, true)
	await _until(func(): return q.party.all(func(id): return party.members[id].state != "walk"), 9.0)
	await _fade(true)
	party.enter(field, q.party)
	monster = Monster.new(q.title, 1.4)
	monster.position = field.MONSTER + FIELD_AT
	add_child(monster)
	monster.rotation.y = 0.0
	shoot_field()
	await _fade(false)
	phase = "field"
	_release()


func _on_tested(_id: String, passed: bool) -> void:
	if monster == null: return
	if passed: monster.hit()
	else: monster.heal()


func outcome(success: bool, summary: String) -> void:
	if phase != "field": return
	phase = "outcome"
	# a failing final test overrides any claim of success (the scene never shows a win the tests deny)
	if success and last_test.values().has("fail") and not last_test.values().has("pass"):
		success = false
		summary = "Reported done, but the last test run failed. " + summary
	if not success: summary = report()
	await _until(func(): return party.idle(), 12.0)
	if str(quest.id).begins_with("mock-"): _mark(quest.id, "completed" if success else "failed")
	result.emit(success, summary)
	monster.name_label.visible = false
	monster.hp_label.visible = false
	monster.hp_back.visible = false
	monster.hp_fill.visible = false
	if success:
		said.emit("Victory: " + summary)
		monster.defeat()
		for id in quest.party: party.members[id].set_state("celebrate")
		field.show_loot(summary)
	else:
		said.emit("Defeat: " + summary)
		monster.enrage()
		for id in quest.party: party.members[id].set_state("down")
		field.show_report(summary)   # hospital scene arrives in milestone 5
	await get_tree().create_timer(5.0).timeout
	phase = "return"
	await _fade(true)
	field.clear()
	monster.queue_free()
	monster = null
	party.enter(hall, quest.party)
	shoot_hall()
	quest = {}
	doing = {}
	await _fade(false)
	phase = "hall"
	_release()


func _release() -> void:
	var h := held
	held = []
	for e in h: on_event(e)


func _fade(out: bool) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0 if out else 0.0, 0.45)
	await tw.finished


func _until(cond: Callable, timeout: float) -> void:
	var t0 := Clock.t
	while not cond.call() and Clock.t - t0 < timeout:
		await get_tree().process_frame


func _process(_dt: float) -> void:
	var lines := []
	if quest.is_empty():
		lines.append("GUILD HALL — waiting for a quest")
	else:
		lines.append("QUEST  %s   (%ds)" % [quest.title, int(Clock.t - quest.started)])
	for id in Party.ORDER:
		if doing.has(id): lines.append("%s: %s" % [Party.CAST[id].name, doing[id]])
	hud.text = "\n".join(lines)
