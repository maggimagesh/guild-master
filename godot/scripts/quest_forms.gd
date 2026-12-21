class_name QuestForms extends Control
## Modal forms on the game area: "Post a quest" (title, details, folder, party + provider per member, turns)
## and the Quest Board (recent quests with their real state). Posting is a POST /api/quests; the scene
## starts only when the backend reports the quest in_progress.

signal posted(id: int)

var api: Api
var dim: ColorRect
var card: PanelContainer
var err: Label


func _init(a: Api) -> void:
	api = a


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_open() -> bool:
	return card != null


func close() -> void:
	if dim: dim.queue_free()
	dim = null
	card = null
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _open(title: String, width := 640.0) -> VBoxContainer:
	close()
	mouse_filter = Control.MOUSE_FILTER_STOP
	dim = ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: close())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", GuildTheme.box(GuildTheme.GLASS, GuildTheme.GOLD, 20, 26, 2))
	card.custom_minimum_size.x = width
	card.gui_input.connect(func(ev): accept_event() if ev is InputEventMouseButton else null)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	var top := HBoxContainer.new()
	var h := GuildTheme.heading(title, 30)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(h)
	var x := Button.new()
	x.text = "✕"
	x.flat = true
	x.add_theme_font_size_override("font_size", 20)
	x.pressed.connect(close)
	top.add_child(x)
	v.add_child(top)
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.18)
	return v


func _field(v: VBoxContainer, label: String, c: Control) -> void:
	v.add_child(GuildTheme.label(label.to_upper(), 13, GuildTheme.GOLD_DIM.lightened(0.25), "Bold"))
	v.add_child(c)


func new_quest(default_repo: String) -> void:
	var v := _open("📜  Post a quest")
	v.add_child(GuildTheme.label("Pin a notice on the board. The party reads it, sets out, and reports back to you.", 15, GuildTheme.MUTED))
	var title := LineEdit.new()
	title.placeholder_text = "e.g. Fix the failing login test"
	_field(v, "Quest", title)
	var body := TextEdit.new()
	body.placeholder_text = "What should be done, and how do we know it is done? (optional)"
	body.custom_minimum_size.y = 110
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_field(v, "Details", body)
	var repo := LineEdit.new()
	repo.text = default_repo
	repo.placeholder_text = "/path/to/your/project"
	_field(v, "Folder (git not required)", repo)
	v.add_child(GuildTheme.label("PARTY — at least two", 13, GuildTheme.GOLD_DIM.lightened(0.25), "Bold"))
	var picks := {}
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	for id in Party.ORDER:
		var cb := CheckBox.new()
		cb.text = "%s — %s" % [GuildTheme.NAMES[id], GuildTheme.TITLES[id]]
		cb.button_pressed = id != "codex"
		cb.add_theme_color_override("font_color", GuildTheme.COLORS[id].lightened(0.2))
		cb.add_theme_color_override("font_pressed_color", GuildTheme.COLORS[id].lightened(0.3))
		cb.add_theme_color_override("font_hover_color", GuildTheme.COLORS[id].lightened(0.4))
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cb)
		var prov := OptionButton.new()
		prov.add_item("Claude")
		prov.add_item("Codex")
		prov.selected = 1 if id == "codex" else 0
		grid.add_child(prov)
		var dot := GuildTheme.label("", 13, GuildTheme.MUTED)
		grid.add_child(dot)
		picks[id] = [cb, prov]
	v.add_child(grid)
	var turns := SpinBox.new()
	turns.min_value = 2
	turns.max_value = 60
	turns.suffix = "turns"
	var trow := HBoxContainer.new()
	trow.add_child(GuildTheme.label("Turn budget before the party must report back", 15, GuildTheme.MUTED))
	trow.add_child(turns)
	v.add_child(trow)
	turns.set_value_no_signal(12)
	err = GuildTheme.label("", 15, GuildTheme.DANGER.lightened(0.2))
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.custom_minimum_size.x = 580
	v.add_child(err)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(130, 46)
	cancel.pressed.connect(close)
	row.add_child(cancel)
	var go := Button.new()
	go.text = "Post quest  ⚔"
	go.custom_minimum_size = Vector2(190, 46)
	var gs := GuildTheme.box(Color(0.55, 0.43, 0.22, 0.9), GuildTheme.GOLD, 10, 10)
	go.add_theme_stylebox_override("normal", gs)
	row.add_child(go)
	v.add_child(row)
	title.grab_focus.call_deferred()
	go.pressed.connect(func():
		var party := Party.ORDER.filter(func(id): return picks[id][0].button_pressed)
		if title.text.strip_edges() == "": err.text = "Give the quest a title."; return
		if party.size() < 2: err.text = "Pick at least two adventurers."; return
		var providers := {}
		for id in party: providers[id] = "codex" if picks[id][1].selected == 1 else "claude"
		go.disabled = true
		err.text = ""
		api.post("/api/quests", {"title": title.text.strip_edges(), "body": body.text.strip_edges(), "repo": repo.text.strip_edges(),
			"party": party, "providers": providers, "max_turns": int(turns.value)}, func(code, d):
			go.disabled = false
			if code == 200 and d is Dictionary and d.has("id"):
				close()
				posted.emit(int(d.id))
			else:
				err.text = String(d.get("error", "")) if d is Dictionary else "The Guild server is not reachable (start ./run.sh)."))


func board(on_open := Callable()) -> void:
	var v := _open("🗂  Quest board", 720)
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 8)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 420)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(holder)
	v.add_child(sc)
	holder.add_child(GuildTheme.label("Loading…", 15, GuildTheme.MUTED))
	api.get_json("/api/quests", func(code, list):
		if holder == null or not is_instance_valid(holder): return
		for c in holder.get_children(): c.queue_free()
		if code != 200 or not list is Array:
			holder.add_child(GuildTheme.label("The Guild server is not reachable.", 15, GuildTheme.DANGER))
			return
		if list.is_empty():
			holder.add_child(GuildTheme.label("No quests yet. Press N to post one.", 15, GuildTheme.MUTED))
		for q in list:
			var row := PanelContainer.new()
			var sb := GuildTheme.box(GuildTheme.GLASS_LIGHT, Color(0.3, 0.3, 0.4), 12, 12)
			sb.shadow_size = 0
			row.add_theme_stylebox_override("panel", sb)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 12)
			row.add_child(h)
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var t := GuildTheme.label("#%d  %s" % [int(q.id), q.title], 18, GuildTheme.CREAM, "Bold")
			t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			t.custom_minimum_size.x = 300
			info.add_child(t)
			var who: Array = q.get("party", []).map(func(id): return "%s (%s)" % [GuildTheme.NAMES.get(id, id), String(q.get("providers", {}).get(id, "")).capitalize()])
			var sub := GuildTheme.label(", ".join(who) + "   ·   " + String(q.get("repo", "")).get_file(), 13, GuildTheme.MUTED)
			sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub.custom_minimum_size.x = 300
			info.add_child(sub)
			h.add_child(info)
			var st: String = q.get("state", "")
			var chip := GuildTheme.chip(GuildTheme.STATE_LABEL.get(st, st), GuildTheme.STATE_COLOR.get(st, GuildTheme.MUTED))
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(chip)
			if on_open.is_valid():
				var b := Button.new()
				b.text = "Follow"
				b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				b.pressed.connect(func(): close(); on_open.call(int(q.id)))
				h.add_child(b)
			holder.add_child(row))


func _unhandled_input(ev: InputEvent) -> void:
	if card and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
