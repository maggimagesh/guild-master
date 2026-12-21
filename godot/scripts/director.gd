class_name Director extends Node3D
## Quest lifecycle and locations. Everything here is triggered by a real signal:
##   quest begins  : live quest state in_progress (or an active quest adopted on connect) / MOCK: first event
##   monster HP    : plan events (done/total) or the Guild's steps_done/steps_total; otherwise unknown
##   telepathy     : state awaiting_master — the scene cuts to the Guild Master in the hall with the real question
##   permission    : a risky command waits (tools/guild_gate.py) — the party steps back, Allow/Deny panel
##   victory       : awaiting_approval / approved / MOCK end = success — loot, then the approval panel
##   failure       : failed / MOCK end = failure / stream died — infirmary with a report from real signals
## State changes that arrive during a transition are applied once the party has arrived.

const FIELD_AT := Vector3(300, 0, 0)
const HOSPITAL_AT := Vector3(-300, 0, 0)
## Keep in sync with RISKY in tools/guild_gate.py (tests: test_guild_gate.py, tests/risky_test.gd)
const RISKY := "(rm\\s+-[a-z]*r[a-z]*f|rm\\s+-[a-z]*f[a-z]*r|git\\s+push\\s+.*(--force|-f\\b)|git\\s+reset\\s+--hard|drop\\s+(table|database)|mkfs|dd\\s+if=|chmod\\s+-R\\s+777|:>\\s*/)"
const MASTER_HOME := Vector3(-2.2, 0, -4.9)

var hall: Hall
var field: Field
var hospital: Hospital
var party: Party
var master: GuildCharacter
var cam: Camera3D
var camdir: CamDirector
var overlay: Control
var ui: GuildUI
var hud: Hud
var bubbles: Bubbles
var audio: GuildAudio
var fade: ColorRect
var monster: Monster
var api: Api
var risky_rx := RegEx.create_from_string("(?i)" + RISKY)

var live := false
var quest := {}            # active quest (live: the backend's quest dict; MOCK: {id, title, party})
var phase := "hall"        # hall | sortie | field | telepathy | outcome | hospital | return
var held: Array = []       # events waiting for the party to arrive
var pending := {}          # the latest quest state that arrived during a transition
var board := {}            # quest id -> {id, title, state, order} on the hall's quest board
var mock_titles := {}      # MOCK: agent -> quest title
var mock_manifest: Array = []
var mock_done := {}        # MOCK: recordings already played
var last_test := {}        # agent -> "pass"/"fail" (for the outcome rule)
var last_error := ""
var last_test_line := ""
var last_chat := {}        # agent -> its last message
var last_to_master := ""   # the agent's real question for the gate
var touched := {"read": {}, "edit": {}, "cmd": {}}
var permission := {}       # the pending risky command
var cam_locked := false
var connected := true
var cost := 0.0
var tokens := 0
signal said(text: String)  # scene notes for the Raw Log
signal result(success: bool, summary: String)   # what the scene showed as the quest outcome (fidelity test)
signal began(q: Dictionary)                     # the chat panel follows the quest the scene shows


func _init(p: Party, c: Camera3D, ov: Control) -> void:
	party = p
	cam = c
	overlay = ov


func _ready() -> void:
	hall = Hall.new()
	add_child(hall)
	field = Field.new()
	field.position = FIELD_AT
	add_child(field)
	field.build_graph()
	hospital = Hospital.new()
	hospital.position = HOSPITAL_AT
	add_child(hospital)
	hospital.build_graph()
	hospital.add_healer()
	party.enter(hall)
	master = GuildCharacter.new(Party.MASTER)
	master.position = MASTER_HOME
	master.rotation.y = PI * 0.15
	add_child(master)
	party.struck.connect(func(_id):
		if monster: monster.hit()
		camdir.shake(0.06)
		audio.sfx("hit"))
	party.tested.connect(_on_tested)
	party.acted.connect(_on_acted)
	camdir = CamDirector.new(cam)
	add_child(camdir)
	camdir.locked = cam_locked
	audio = GuildAudio.new()
	add_child(audio)
	# 2D layers on the game area: white-out fade, bubbles, quest card, decision panels
	fade = ColorRect.new()
	fade.color = Color(0.96, 0.95, 1.0, 0.0)   # anime white-out transition
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(fade)
	bubbles = Bubbles.new(cam)
	overlay.add_child(bubbles)
	hud = Hud.new()
	overlay.add_child(hud)
	ui = GuildUI.new()
	overlay.add_child(ui)
	ui.answered.connect(func(text, to): _send_say(text, to, "Answer sent. The party listens…"))
	ui.instruction.connect(func(text, to): _send_say(text, to, "Instruction sent. The healer patches them up…"))
	ui.approved.connect(func(): _decide("approve", {}, "Approved."))
	ui.rejected.connect(func(text): _decide("reject", {"text": text}, "Rejected."))
	ui.permitted.connect(_permit)
	ui.dismissed.connect(func():
		ui.close()
		if phase == "hospital": _return_home())
	shoot_hall()
	audio.play_music("hall")


# ------------------------------------------------------------------ camera
func shoot_hall() -> void:
	if not cam_locked: camdir.cut(Vector3(0.6, 2.4, 5.4), Vector3(-0.4, 1.0, -2.4), Vector3(-0.4, 1.0, -2.4))


func shoot_field() -> void:
	if not cam_locked: camdir.cut(FIELD_AT + Vector3(3.4, 2.3, 5.0), FIELD_AT + Vector3(-0.3, 1.0, -2.2), FIELD_AT + Field.MONSTER)


func shoot_hospital() -> void:
	if not cam_locked: camdir.cut(HOSPITAL_AT + Vector3(-1.2, 2.6, 4.4), HOSPITAL_AT + Vector3(0.6, 0.8, -1.8), HOSPITAL_AT + Vector3(0, 0.8, -2.4))


func shoot_master() -> void:
	if not cam_locked: camdir.cut(master.position + Vector3(1.6, 1.6, 2.6), master.position + Vector3(0, 1.35, 0), master.position)


# ------------------------------------------------------------------ inputs from main.gd
func set_live(a: Api) -> void:
	live = true
	api = a


## MOCK: map each recorded session's agent to its quest title.
func load_mock(manifest: Array) -> void:
	mock_manifest = manifest
	for m in manifest:
		if m.has("follows"): continue
		mock_titles[m.agent] = m.title
		board["mock-" + m.file] = {"id": "mock-" + m.file, "title": m.title, "state": "posted", "order": board.size()}
	_board()


func fetch_board() -> void:   # live: real quests (and adopt an active one) from GET /api/quests
	api.get_json("/api/quests", func(code, list):
		if code != 200 or not list is Array: return
		var active: Dictionary = {}
		for q in list:
			board[int(q.id)] = {"id": int(q.id), "title": q.title, "state": q.state, "order": -int(q.id)}
			if active.is_empty() and q.state in ["in_progress", "awaiting_master", "awaiting_permission", "awaiting_approval", "failed"]:
				active = q
		_board()
		if not active.is_empty() and quest.is_empty() and phase == "hall":
			on_quest(active)
			if active.state == "awaiting_permission":
				api.get_json("/api/quests/%s/permission" % Api.qid(active.id), func(c2, perms):
					if c2 == 200 and perms is Array and perms.size(): on_permission({"permission": perms[0]})))


func on_connection(st: String) -> void:
	var was := connected
	connected = st != "disconnected"
	ui.set_disconnected(not connected)
	if not connected:
		held.clear()
		for id in party.queues: party.queues[id] = []
		hud.set_footer("waiting (connection lost)")
	elif not was and live:
		fetch_board()   # show whatever really happened while we were away


func _board() -> void:
	var list := board.values()
	list.sort_custom(func(a, b): return a.order < b.order)
	hall.set_quests(list)


func _mark(id, state: String) -> void:
	if board.has(id):
		board[id].state = state
		_board()


# ------------------------------------------------------------------ real events -> scene
func on_event(e: Dictionary) -> void:
	var id: String = e.get("agent", "")
	if live and not quest.is_empty() and e.has("quest_id") and int(e.quest_id) != int(quest.id): return
	if phase in ["sortie", "outcome", "return"]:
		held.append(e)
		return
	if not live and quest.is_empty() and phase == "hall" and mock_titles.has(id) and not e.type in ["end"]:
		var m := _next_mock(id)
		if not m.is_empty():
			begin({"id": "mock-" + m.file, "title": m.title, "party": [id], "state": "in_progress", "mock": m})
			held.append(e)
			return
	if e.type == "plan" and int(e.get("total", 0)) > 0:
		if monster: monster.set_hp(int(e.total), int(e.get("done", 0)))
		hud.set_hp(int(e.total), int(e.get("done", 0)))
	if e.type in ["warning", "end"] and e.status in ["fail", "failure"]:
		last_error = e.summary
	if e.type == "test" and e.status in ["pass", "fail"]:
		last_test[id] = e.status   # from RECEIVED events: the outcome must not depend on animation timing
		last_test_line = "%s → %s" % [e.get("target", "tests"), String(e.summary).strip_edges().get_slice("\n", 0)]
	if e.type == "chat": last_chat[id] = e.summary
	if e.type == "scout" and e.status == "start": touched.read[e.target] = true
	if e.type == "attack" and e.status == "start": touched.edit[e.target] = true
	if e.type == "channel" and e.status == "start": touched.cmd[e.target] = true
	if e.type == "end":
		if e.get("cost") != null: cost += float(e.cost)
		if e.get("tokens") != null: tokens += int(e.tokens)
	if e.type in ["channel", "scout"] and e.status == "start" and risky_rx.search(String(e.target)):
		var gated: bool = live and quest.get("providers", {}).get(id, "claude") == "claude"
		party.members[id].set_state("hurt") if not gated else null
		ui.toast("⚠ %s runs a risky command %s" % [GuildTheme.NAMES.get(id, id), "— with your permission" if gated else "WITHOUT a gate (Codex)"], not gated)
		audio.sfx("alert")
	if party.members.has(id) and party.members[id].visible: party.push(e)
	if not live and e.type == "end" and quest.get("mock", {}).get("agent", "") == id:
		outcome(e.status == "success", e.summary)   # MOCK: the recording is one complete task run


func _next_mock(agent: String) -> Dictionary:
	for m in mock_manifest:
		if m.agent == agent and not mock_done.has(m.file):
			mock_done[m.file] = true
			return m
	return {}


func _on_acted(e: Dictionary, did: String) -> void:
	if did == "": return
	var id: String = e.agent
	var verb: String = {"scouts": "📖 reads ", "strikes": "⚔ edits ", "channels": "✦ runs ", "tests pass": "✔ tests pass",
		"tests fail": "✖ tests fail", "thinks": "💭 thinking…", "speaks": "💬 speaks"}.get(did, did)
	var tgt := String(e.get("target", "")).get_file() if e.type in ["scout", "attack"] else String(e.get("target", "")).substr(0, 48)
	hud.set_beat(id, verb + (tgt if verb.ends_with(" ") else ""))
	if not cam_locked and phase == "field": camdir.focus(party.members[id])
	match did:
		"scouts": audio.sfx("page", -12.0)
		"strikes": audio.sfx("swing", -8.0); Fx.hit(self, party.members[id].global_position + Vector3(0, 1.2, -0.6)) if phase == "field" else null
		"the command succeeds", "tests pass": audio.sfx("spell", -10.0); _orb(id)
		"the command fails", "tests fail", "the edit fails": audio.sfx("fail", -8.0)
		"thinks":
			bubbles.say(party.members[id], id, String(e.summary).substr(0, 160), "thought", 3.0)
		"speaks":
			party.members[id].speak(3.0)


func _orb(id: String) -> void:
	if phase == "field" and monster:
		Fx.orb(self, party.members[id].global_position + Vector3(0, 1.4, 0), monster.global_position + Vector3(0, 0.6, 0))


func _on_tested(_id: String, passed: bool) -> void:
	if monster == null: return
	if passed: monster.hit()
	else:
		monster.heal()
		Fx.heal(self, monster.global_position + Vector3(0, 0.5, 0))


## Real party chat (from the backend's messages): speech bubbles and handoffs.
func on_message(m: Dictionary) -> void:
	if live and not quest.is_empty() and int(m.get("quest_id", -1)) != int(quest.id): return
	var s: String = m.get("sender", "")
	var to: String = m.get("to_", "all")
	if party.members.has(s) and party.members[s].visible:
		var kind := "telepathy" if to == "master" and phase in ["field", "telepathy"] else "speech"
		var head: String = ("→ " + GuildTheme.NAMES.get(to, to) + ": ") if party.members.has(to) else ""
		bubbles.say(party.members[s], s, head + String(m.get("body", "")), kind, 6.0)
		party.members[s].speak(3.5)
		_voice(s, String(m.get("body", "")))
		last_chat[s] = m.get("body", "")
		if to == "master" or m.get("intent") == "question": last_to_master = "%s|%s" % [s, m.get("body", "")]
	elif s == "master" and phase in ["hall", "telepathy"] and not String(m.get("body", "")).begins_with("New quest"):
		bubbles.say(master, "master", String(m.get("body", "")), "speech", 5.0)


func on_permission(d: Dictionary) -> void:
	var p: Dictionary = d.get("permission", d)
	if quest.is_empty() or int(p.get("quest_id", -1)) != int(quest.get("id", -2)): return
	if String(p.get("decision", "")) != "":
		if ui.is_open() and permission.get("id") == p.get("id"): ui.close()
		permission = {}
		return
	if permission.get("id") == p.get("id"): return   # the event and the state change both arrive: open once
	permission = p
	audio.sfx("alert")
	var who: String = GuildTheme.NAMES.get(p.agent, p.agent)
	if party.members.has(p.agent):
		bubbles.say(party.members[p.agent], p.agent, "May I run this? " + String(p.command), "shout", 8.0)
	ui.permission_gate(who, p.command)
	said.emit("%s waits at the gate for permission: %s" % [who, p.command])


# ------------------------------------------------------------------ quest states (live)
func on_quest(q: Dictionary) -> void:
	var st: String = q.get("state", "")
	board[int(q.id)] = {"id": int(q.id), "title": q.get("title", ""), "state": st, "order": -int(q.id)}
	_board()
	if quest.is_empty() and phase == "hall" and st in ["in_progress", "awaiting_master", "awaiting_permission", "awaiting_approval", "failed"]:
		begin(q)
		return
	if quest.is_empty() or int(q.id) != int(quest.id): return
	quest.merge(q, true)
	hud.show_quest(quest, hud.where_l.text)
	if phase in ["sortie", "outcome", "return"]:
		pending = q
		return
	_apply(q)


func _apply(q: Dictionary) -> void:
	var st: String = q.get("state", "")
	said.emit("quest state: " + st)
	match st:
		"in_progress":
			if ui.is_open() and phase != "outcome": ui.close()
			if phase == "hospital": _back_to_field()
			elif phase == "telepathy": _end_telepathy()
		"awaiting_master":
			if phase in ["field", "hall"]: _telepathy()
		"awaiting_permission":
			if permission.is_empty():
				api.get_json("/api/quests/%s/permission" % Api.qid(q.id), func(c, perms):
					if c == 200 and perms is Array and perms.size(): on_permission({"permission": perms[0]}))
		"awaiting_approval":
			if phase == "telepathy": _end_telepathy()
			if phase == "field": outcome(true, String(last_chat.values().back()) if last_chat.size() else "All party members reported done.")
		"approved":
			ui.close()
			if phase in ["field", "outcome", "telepathy"]: _return_home()
		"rejected":
			ui.close()
			if phase != "hall": _return_home()
		"failed":
			if phase == "telepathy": _end_telepathy()
			if phase == "field": outcome(false, last_error if last_error != "" else "The quest failed.")


# ------------------------------------------------------------------ lifecycle
func begin(q: Dictionary) -> void:
	quest = q.duplicate()
	quest.started = Clock.t
	for k in ["party"]: if not quest.has(k): quest[k] = Party.ORDER
	last_test = {}
	last_error = ""
	last_test_line = ""
	last_chat = {}
	last_to_master = ""
	touched = {"read": {}, "edit": {}, "cmd": {}}
	permission = {}
	cost = 0.0
	tokens = 0
	pending = q if live and q.get("state", "") != "in_progress" else {}   # adopted mid-quest: apply on arrival
	phase = "sortie"
	if not live: _mark(q.id, "in_progress")
	began.emit(quest)
	hud.show_quest(quest, "GUILD HALL · BRIEFING")
	said.emit("Quest begins: " + String(q.title))
	var ids: Array = quest.party.filter(func(id): return party.members.has(id))
	# the Guild Master pins the notice on the board, the party gathers to read it, then heads out
	master.walk_to(PackedVector3Array([Vector3(-3.4, 0, -5.4)]), "wave", PI)
	bubbles.say(master, "master", "New quest: " + String(q.title), "shout", 3.5)
	audio.sfx("page")
	for id in ids:
		party.members[id].walk_to(party.route(party.members[id].position, Vector3(Hall.BOARD[id][0], 0, Hall.BOARD[id][1]), id), "idle", PI, true)
	await _until(func(): return ids.all(func(id): return party.members[id].state != "walk"), 6.0)
	await _wait(1.2)
	master.walk_to(PackedVector3Array([MASTER_HOME]), "idle", PI * 0.15)
	for id in ids:
		party.members[id].walk_to(party.route(party.members[id].position, Hall.DOOR, id), "idle", PI / 2, true)
	await _until(func(): return ids.all(func(id): return party.members[id].state != "walk"), 9.0)
	audio.sfx("door")
	await _fade(true)
	for id in party.members: party.members[id].visible = id in ids
	party.enter(field, ids)
	monster = Monster.new(q.title, 1.4)
	monster.position = field.MONSTER + FIELD_AT
	add_child(monster)
	if int(quest.get("steps_total", 0)) > 0: monster.set_hp(int(quest.steps_total), int(quest.get("steps_done", 0)))
	shoot_field()
	hud.set_where("WHISPERING FOREST · BATTLE")
	audio.play_music("battle")
	await _fade(false)
	phase = "field"
	_release()
	_apply_pending()


## Telepathy: the agent needs the Guild Master. The scene cuts to the hall, the question floats above him.
func _telepathy() -> void:
	var parts := last_to_master.split("|", true, 1)
	var asker: String = parts[0] if parts.size() == 2 else (quest.party[0] if quest.party.size() else "")
	var question: String = parts[1] if parts.size() == 2 else "The party is waiting for your word."
	if phase == "field":
		phase = "telepathy"
		for id in quest.party: if party.members.has(id): party.members[id].set_state("channeling")
		await _fade(true)
		shoot_master()
		hud.set_where("GUILD HALL · TELEPATHY")
		await _fade(false)
	master.set_state("think")
	bubbles.say(master, asker, question, "telepathy", 30.0)
	audio.sfx("spell", -6.0)
	ui.question_gate(GuildTheme.NAMES.get(asker, asker), question, asker if asker != "" else "all")
	said.emit("%s asks via telepathy; the party waits at the gate" % GuildTheme.NAMES.get(asker, asker))
	print("SCENE the party waits at the gate")   # the live smoke test looks for this


func _end_telepathy() -> void:
	ui.close()
	bubbles.clear()
	master.set_state("idle")
	if phase != "telepathy": return
	await _fade(true)
	shoot_field()
	hud.set_where("WHISPERING FOREST · BATTLE")
	for id in quest.party: if party.members.has(id): party.members[id].set_state("ready")
	await _fade(false)
	phase = "field"


func outcome(success: bool, summary: String) -> void:
	if phase != "field": return
	phase = "outcome"
	# a failing final test overrides any claim of success (the scene never shows a win the tests deny)
	if success and last_test.values().has("fail") and not last_test.values().has("pass"):
		success = false
		summary = "Reported done, but the last test run failed. " + summary
	await _until(func(): return party.idle(), 10.0)
	if not live: _mark(quest.id, "completed" if success else "failed")
	result.emit(success, summary)
	print("SCENE outcome %s" % ("victory" if success else "defeat"))
	monster.name_label.visible = false
	monster.hp_label.visible = false
	monster.hp_back.visible = false
	monster.hp_fill.visible = false
	if success:
		said.emit("Victory: " + summary)
		monster.defeat()
		Fx.confetti(self, monster.global_position + Vector3(0, 1.5, 0))
		audio.sfx("victory", -4.0)
		for id in quest.party: if party.members.has(id): party.members[id].set_state("celebrate")
		field.clear()   # a second report (after feedback) replaces the first scroll
		field.show_loot(summary)
		if not cam_locked and quest.party.size(): camdir.focus(party.members[quest.party[0]], "hero")
		if live:
			_approval_panel(summary)
			phase = "field"   # stays in the field until the Guild Master decides (approved/rejected state)
			_release()
			_apply_pending()
			return
		await _wait(5.0)
		await _return_home()
	else:
		said.emit("Defeat: " + summary)
		monster.enrage()
		audio.sfx("defeat", -4.0)
		for id in quest.party: if party.members.has(id): party.members[id].set_state("down")
		await _wait(3.0)
		await _to_hospital()


func _approval_panel(summary: String) -> void:
	api.get_json("/api/quests/%s/diff" % Api.qid(quest.id), func(code, d):
		var lines := []
		if code == 200 and d is Dictionary:
			for f in d.get("files", []):
				lines.append(("%s  (binary)" % f.file) if f.get("binary", false) else "%s   +%d −%d" % [f.file, f.added, f.removed])
		ui.approval_gate(summary, "\n".join(lines.slice(0, 14)) + ("\n… and %d more" % (lines.size() - 14) if lines.size() > 14 else ""),
			d.get("undoable", true) if d is Dictionary else true))


## Failure: the party is carried to the infirmary; the report comes from received events only.
func _to_hospital() -> void:
	phase = "return"
	await _fade(true)
	field.clear()
	if monster:
		monster.queue_free()
		monster = null
	hospital.patients = quest.party.duplicate()
	party.enter(hospital, quest.party)
	for id in quest.party: if party.members.has(id): party.members[id].set_state("sit")
	shoot_hospital()
	hud.set_where("INFIRMARY")
	audio.play_music("hall", 0.85)
	await _fade(false)
	phase = "hospital"
	ui.failure_report(_report(), quest.party, live)
	var m: Dictionary = quest.get("mock", {})
	if not live:
		for f in mock_manifest:   # MOCK: the recording that follows this one carries the real instruction
			if f.get("follows", "") == m.get("file", ""):
				await _wait(1.5)
				ui.type_recorded(f.instruction)
				await _wait(f.instruction.length() / 25.0 + 2.5)
				ui.close()
				await _back_to_field(f)
				return
		await _wait(5.0)
		ui.close()
		await _return_home()
	_release()
	_apply_pending()


func _report() -> Array:
	var r := []
	var did := []
	if touched.read.size(): did.append("Looked at: " + ", ".join(touched.read.keys().map(func(k): return String(k).get_file()).slice(0, 6)))
	if touched.edit.size(): did.append("Edited: " + ", ".join(touched.edit.keys().map(func(k): return String(k).get_file()).slice(0, 6)))
	if touched.cmd.size(): did.append("Ran: " + ", ".join(touched.cmd.keys().map(func(k): return String(k).substr(0, 40)).slice(0, 4)))
	r.append(["What the party tried", "\n".join(did) if did.size() else "No tool activity was reported."])
	if last_test_line != "": r.append(["Last test run", last_test_line])
	if last_error != "": r.append(["Last error", last_error.substr(0, 400)])
	var why := "The agents stopped without reporting success."
	if "stopped without" in last_error or "could not start" in last_error: why = "The agent process died or could not start."
	elif "Out of turns" in last_error: why = "The party ran out of turns."
	elif last_test.values().has("fail") or "failing" in last_error.to_lower() or " failed" in last_error.to_lower():
		why = "Tests were still failing at the end."
	elif last_chat.values().any(func(c): return "contradict" in String(c).to_lower() or "impossible" in String(c).to_lower()):
		why = "An agent says the task is contradictory or impossible."
	r.append(["Diagnosis (rule-based)", why])
	for id in quest.party:
		if last_chat.has(id): r.append([GuildTheme.NAMES.get(id, id) + "'s last words", String(last_chat[id]).substr(0, 300)])
	return r


## Back from the infirmary to the field: only when the backend reports the quest in_progress again (or MOCK retry).
func _back_to_field(mock_next := {}) -> void:
	phase = "sortie"
	ui.close()
	await _fade(true)
	party.enter(field, quest.party)
	for id in quest.party: if party.members.has(id): party.members[id].visible = true
	monster = Monster.new(String(quest.title), 1.4)
	monster.position = field.MONSTER + FIELD_AT
	add_child(monster)
	shoot_field()
	hud.set_where("WHISPERING FOREST · REMATCH")
	audio.play_music("battle")
	await _fade(false)
	last_test = {}
	last_error = ""
	if not mock_next.is_empty():
		quest.mock = mock_next
		mock_done[mock_next.file] = true
	phase = "field"
	_release()
	_apply_pending()


func _return_home() -> void:
	phase = "return"
	ui.close()
	bubbles.clear()
	await _fade(true)
	field.clear()
	if monster:
		monster.queue_free()
		monster = null
	for id in party.members: party.members[id].visible = true
	party.enter(hall)
	shoot_hall()
	quest = {}
	hud.show_quest({})
	audio.play_music("hall")
	await _fade(false)
	phase = "hall"
	pending = {}
	_release()
	if live: fetch_board()   # another quest may already be waiting


## A state change that arrived while the party was in transit: apply it now (live), once.
func _apply_pending() -> void:
	if pending.is_empty() or not live: return
	var p := pending
	pending = {}
	_apply(p)


func _release() -> void:
	var h := held
	held = []
	for e in h: on_event(e)


# ------------------------------------------------------------------ requests (live)
func _send_say(text: String, to: String, note: String) -> void:
	if not live or quest.is_empty(): return
	ui.set_status("Sending…")
	api.post("/api/quests/%s/say" % Api.qid(quest.id), {"text": text, "to": to}, func(code, _d):
		if code == 200:
			ui.set_status(note)
			said.emit("Guild Master: " + text)
		else: ui.set_status("Could not reach the Guild (HTTP %d). Try again." % code))


func _decide(act: String, body: Dictionary, note: String) -> void:
	if not live or quest.is_empty(): return
	ui.set_status("Sending…")
	api.post("/api/quests/%s/%s" % [Api.qid(quest.id), act], body, func(code, _d):
		ui.set_status(note if code == 200 else "Could not reach the Guild (HTTP %d)." % code))


func _permit(allow: bool) -> void:
	if permission.is_empty(): return
	var p := permission
	api.post("/api/quests/%s/permission/%s/decide" % [Api.qid(p.quest_id), p.id], {"decision": "allow" if allow else "deny"}, func(code, _d):
		if code == 200:
			ui.close()
			ui.toast(("Allowed: " if allow else "Denied: ") + String(p.command).substr(0, 60), not allow)
		else: ui.set_status("Could not reach the Guild (HTTP %d)." % code))


func halt() -> void:
	if live and not quest.is_empty():
		api.post("/api/quests/%s/halt" % Api.qid(quest.id), {}, func(code, _d):
			ui.toast("The party halts — tell them what to do next." if code == 200 else "Halt failed (HTTP %d)" % code))


# ------------------------------------------------------------------ helpers
## Read a real message aloud with the system's text-to-speech: one voice, a pitch per character. M mutes it with
## the music; GUILD_VOICES=0 turns it off; capture and test runs never speak.
const VOICE := {"claude-a": ["+Annie", "+female2"], "claude-b": ["+Alicia", "+female3"], "codex": ["+Belinda", "+female4"],
	"master": ["+Edward", "+male1", ""]}   # espeak variants via speech-dispatcher; any English voice as fallback
const PITCH := {"claude-a": 1.1, "claude-b": 1.25, "codex": 1.35, "master": 0.85}
var _voices := {}
func _voice(who: String, text: String) -> void:
	if audio.muted or OS.get_environment("GUILD_VOICES") == "0" or DisplayServer.get_name() == "headless": return
	if not live or "--shots" in " ".join(OS.get_cmdline_user_args()): return
	if _voices.is_empty():
		var en: Array = Array(DisplayServer.tts_get_voices_for_language("en"))
		if en.is_empty(): return
		var gb := en.filter(func(v): return String(v).begins_with("English (Great Britain)"))
		var pool: Array = gb if gb.size() else en
		for id in VOICE:
			_voices[id] = pool[0]
			for suffix in VOICE[id]:
				var hit := pool.filter(func(v): return suffix != "" and String(v).ends_with(suffix))
				if hit.size():
					_voices[id] = hit[0]
					break
	DisplayServer.tts_speak(text.substr(0, 280), _voices.get(who, _voices.values()[0]), 70, PITCH.get(who, 1.0), 1.05)



func _fade(out: bool) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0 if out else 0.0, 0.45)
	await tw.finished


func _wait(secs: float) -> void:
	var t0 := Clock.t
	while Clock.t - t0 < secs:
		await get_tree().process_frame


func _until(cond: Callable, timeout: float) -> void:
	var t0 := Clock.t
	while not cond.call() and Clock.t - t0 < timeout:
		await get_tree().process_frame


func _process(_dt: float) -> void:
	if quest.is_empty() or not quest.has("started"): return
	var s := int(Clock.t - quest.started)
	var extra := []
	if cost > 0.0: extra.append("$%.3f" % cost)
	if tokens > 0: extra.append("%d tokens" % tokens)
	if not live: extra.append("MOCK · replaying recorded sessions")
	hud.set_footer("⏱ %d:%02d%s" % [s / 60, s % 60, ("   ·   " + "   ·   ".join(extra)) if extra.size() else ""])
