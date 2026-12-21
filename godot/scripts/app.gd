extends Control
## Window layout: the game (3/4, a SubViewport running main.gd) and the Party Chat (1/4), plus the toolbar,
## key hints and quest forms over the game. V toggles the chat; the game then takes the full width.

class GameView extends SubViewportContainer:
	## Keys typed into the chat box must not also reach the game (C, L, H… are hotkeys there).
	func _propagate_input_event(ev: InputEvent) -> bool:
		if ev is InputEventKey:
			var f := get_viewport().gui_get_focus_owner()
			if f is LineEdit or f is TextEdit: return false
		return true

var world: Node3D          # main.gd
var game: GameView
var chat: ChatPanel
var forms: QuestForms
var hints: Label
var halt_at := -10.0
var chat_btn: Button


func _ready() -> void:
	theme = GuildTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var split := HBoxContainer.new()
	split.set_anchors_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 0)
	add_child(split)
	game = GameView.new()
	game.stretch = true
	game.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game.size_flags_stretch_ratio = 3.0
	game.focus_mode = Control.FOCUS_CLICK
	split.add_child(game)
	var vp := SubViewport.new()
	vp.audio_listener_enable_3d = true
	vp.physics_object_picking = false
	game.add_child(vp)
	var gold := ColorRect.new()   # thin gold seam between the game and the chat
	gold.color = GuildTheme.GOLD_DIM
	gold.custom_minimum_size.x = 2
	split.add_child(gold)
	chat = ChatPanel.new()
	chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat.size_flags_stretch_ratio = 1.0
	chat.custom_minimum_size.x = 340
	split.add_child(chat)
	world = load("res://scripts/main.gd").new()
	vp.add_child(world)
	_wire()
	if "--no-chat" in OS.get_cmdline_user_args(): toggle_chat()
	world.act.connect(_on_act)


func _on_act(n: String, _t: String) -> void:   # scripted --act steps (screenshots, tests)
	match n:
		"form": _new_quest()
		"board": _board()
		"close": forms.close()
		"chat": toggle_chat()


func _wire() -> void:
	var d: Director = world.director
	var ov: Control = world.overlay
	_toolbar(ov)
	forms = QuestForms.new(world.api if world.api else Api.new())
	if forms.api.get_parent() == null: add_child(forms.api)
	ov.add_child(forms)
	forms.posted.connect(func(id):
		d.ui.toast("Quest #%d pinned to the board" % id)
		_focus(id))
	chat.set_live(not world.mock)
	chat.send.connect(func(text, to):
		if chat.quest_id < 0: return
		world.api.post("/api/quests/%d/say" % chat.quest_id, {"text": text, "to": to}, func(code, _r):
			if code != 200: chat.system("Could not send (HTTP %d)." % code)))
	d.began.connect(func(q):
		if q.id is String: chat.clear(); chat.set_quest(q); chat.system("Replaying a recorded session: " + String(q.title))
		elif int(q.id) != chat.quest_id: _focus(int(q.id)))
	var bus: EventBus = world.bus
	bus.message.connect(func(m):
		if chat.quest_id < 0 and m.has("quest_id"): _focus(int(m.quest_id))
		elif int(m.get("quest_id", -1)) == chat.quest_id: chat.add_message(m))
	bus.event.connect(func(e):
		if world.mock or int(e.get("quest_id", -1)) == chat.quest_id: chat.add_activity(e))
	bus.turn.connect(func(qid, agent): if qid == chat.quest_id: chat.set_typing(agent))
	bus.quest.connect(func(q):
		if int(q.get("id", -1)) != chat.quest_id: return
		chat.set_quest(q)
		var st: String = q.get("state", "")
		if st != "in_progress": chat.set_typing("")
		if st in ["awaiting_master", "awaiting_approval", "approved", "rejected", "failed", "awaiting_permission"]:
			chat.system("— %s —" % GuildTheme.STATE_LABEL.get(st, st)))
	bus.connection.connect(func(st):
		if st == "disconnected": chat.system("Connection to the Guild lost. Reconnecting…"))


## The chat follows one quest: load its whole history once, then live messages append.
func _focus(id: int) -> void:
	chat.quest_id = id
	chat.clear()
	world.api.get_json("/api/quests/%d" % id, func(code, r):
		if code != 200 or not r is Dictionary or chat.quest_id != id: return
		chat.set_quest(r.quest)
		for m in r.messages: chat.add_message(m))


func _toolbar(ov: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.position.y = 18
	bar.offset_right = -20
	ov.add_child(bar)
	var spec := [["📜  New quest", "N", func(): _new_quest()], ["🗂  Board", "B", func(): _board()],
		["✋  Halt", "H H", func(): world.director.halt()], ["🎥  Camera", "C", func(): world.director.camdir.cycle()],
		["📄  Raw log", "L", func(): world.raw.toggle()]]
	for s in spec:
		var b := Button.new()
		b.text = s[0]
		b.tooltip_text = "Shortcut: " + s[1]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(s[2])
		bar.add_child(b)
	chat_btn = Button.new()
	chat_btn.text = "💬  Hide chat"
	chat_btn.tooltip_text = "Shortcut: V"
	chat_btn.focus_mode = Control.FOCUS_NONE
	chat_btn.add_theme_font_size_override("font_size", 15)
	chat_btn.pressed.connect(toggle_chat)
	bar.add_child(chat_btn)
	hints = GuildTheme.label("N new quest  ·  B board  ·  V chat  ·  C camera  ·  L raw log  ·  H H halt  ·  F2 quality  ·  K compact  ·  M mute", 13, Color(GuildTheme.CREAM, 0.7))
	hints.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints.offset_bottom = -10
	hints.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hints.add_theme_constant_override("outline_size", 5)
	ov.add_child(hints)


func toggle_chat() -> void:
	chat.visible = not chat.visible
	chat.get_parent().get_child(chat.get_index() - 1).visible = chat.visible   # the gold seam
	chat_btn.text = "💬  Hide chat" if chat.visible else "💬  View chat"


func _new_quest() -> void:
	if world.mock:
		world.director.ui.toast("MOCK replay: quests cannot be posted. Start the Guild with ./run.sh")
		return
	forms.new_quest(OS.get_environment("GUILD_REPO"))


func _board() -> void:
	if world.mock:
		world.director.ui.toast("MOCK replay: the board shows the recorded quests in the hall.")
		return
	forms.board(func(id):
		_focus(id)
		world.api.get_json("/api/quests/%d" % id, func(code, r):
			if code == 200 and r is Dictionary: world.director.on_quest(r.quest)))


func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	var inner := (game.get_child(0) as SubViewport).gui_get_focus_owner()
	return f is LineEdit or f is TextEdit or inner is LineEdit or inner is TextEdit


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo) or _typing(): return
	match ev.keycode:
		KEY_N: _new_quest()
		KEY_B: _board()
		KEY_V: toggle_chat()
		KEY_M:
			world.director.audio.toggle_mute()
			world.director.ui.toast("Sound off" if world.director.audio.muted else "Sound on")
		KEY_H:
			if Clock.t - halt_at < 1.0: world.director.halt()
			else: world.director.ui.toast("Press H again to halt the party")
			halt_at = Clock.t
		_: return
	get_viewport().set_input_as_handled()
