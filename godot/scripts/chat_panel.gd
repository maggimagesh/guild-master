class_name ChatPanel extends PanelContainer
## Party Chat: the right quarter of the window. What each adventurer really says (backend messages), short
## activity lines from real tool events, whose turn it is, and a box to talk to the party.

signal send(text: String, to: String)

var list: VBoxContainer
var scroll: ScrollContainer
var title_l: Label
var sub_l: Label
var typing_l: Label
var input: LineEdit
var to_pick: OptionButton
var send_b: Button
var quest_id := -1
var last_activity := {}   # agent -> Label (activity lines collapse into one per agent run)
var typing := ""
var live := true


func _ready() -> void:
	add_theme_stylebox_override("panel", GuildTheme.box(Color(0.05, 0.06, 0.11, 0.97), Color(0, 0, 0, 0), 0, 0, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	# header
	var head := PanelContainer.new()
	var hb := GuildTheme.box(Color(0.09, 0.1, 0.18), Color(0, 0, 0, 0), 0, 16, 0)
	hb.border_width_bottom = 1
	hb.border_color = GuildTheme.GOLD_DIM
	hb.shadow_size = 0
	head.add_theme_stylebox_override("panel", hb)
	var hv := VBoxContainer.new()
	head.add_child(hv)
	title_l = GuildTheme.heading("Party Chat", 22)
	hv.add_child(title_l)
	sub_l = GuildTheme.label("No quest yet", 14, GuildTheme.MUTED)
	sub_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hv.add_child(sub_l)
	var avatars := HBoxContainer.new()
	avatars.add_theme_constant_override("separation", 6)
	for id in Party.ORDER:
		avatars.add_child(GuildTheme.chip(GuildTheme.NAMES[id], GuildTheme.COLORS[id], 13))
	hv.add_child(avatars)
	v.add_child(head)
	# messages
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: pad.add_theme_constant_override("margin_" + side, 12)
	scroll.add_child(pad)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	pad.add_child(list)
	v.add_child(scroll)
	typing_l = GuildTheme.label("", 14, GuildTheme.MUTED)
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 14)
	tm.add_theme_constant_override("margin_bottom", 4)
	tm.add_child(typing_l)
	v.add_child(tm)
	# composer
	var comp := PanelContainer.new()
	var cb := GuildTheme.box(Color(0.09, 0.1, 0.18), Color(0, 0, 0, 0), 0, 12, 0)
	cb.border_width_top = 1
	cb.border_color = GuildTheme.GOLD_DIM
	cb.shadow_size = 0
	comp.add_theme_stylebox_override("panel", cb)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	comp.add_child(cv)
	var row1 := HBoxContainer.new()
	row1.add_child(GuildTheme.label("To", 14, GuildTheme.MUTED))
	to_pick = OptionButton.new()
	to_pick.add_item("Whole party")
	to_pick.set_item_metadata(0, "all")
	for id in Party.ORDER:
		to_pick.add_item(GuildTheme.NAMES[id])
		to_pick.set_item_metadata(to_pick.item_count - 1, id)
	to_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to_pick.add_theme_font_size_override("font_size", 14)
	row1.add_child(to_pick)
	cv.add_child(row1)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	input = LineEdit.new()
	input.placeholder_text = "Message the party…"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(func(_t): _send())
	row2.add_child(input)
	send_b = Button.new()
	send_b.text = "Send"
	send_b.pressed.connect(_send)
	row2.add_child(send_b)
	cv.add_child(row2)
	v.add_child(comp)
	set_quest({})
	system("Post a quest (N) and your party's conversation appears here.")


func _send() -> void:
	var t := input.text.strip_edges()
	if t == "" or quest_id < 0: return
	send.emit(t, to_pick.get_item_metadata(to_pick.selected))
	input.text = ""


func set_live(on: bool) -> void:
	live = on
	if not on:
		input.editable = false
		input.placeholder_text = "MOCK replay: read-only"
		send_b.disabled = true


func set_quest(q: Dictionary) -> void:
	if q.is_empty():
		sub_l.text = "No quest yet"
		input.editable = false
		send_b.disabled = true
		return
	quest_id = -1 if q.id is String else int(q.id)   # MOCK quests have string ids and cannot be messaged
	sub_l.text = ("Quest #%d · " % quest_id if quest_id >= 0 else "") + String(q.get("title", ""))
	input.editable = live
	send_b.disabled = not live


func clear() -> void:
	for c in list.get_children(): c.queue_free()
	last_activity = {}


## A real party message.
func add_message(m: Dictionary) -> void:
	var s: String = m.get("sender", "system")
	var to: String = m.get("to_", "all")
	last_activity.erase(s)
	var mine := s == "master"
	var col: Color = GuildTheme.COLORS.get(s, GuildTheme.MUTED)
	var wrap := HBoxContainer.new()
	wrap.alignment = BoxContainer.ALIGNMENT_END if mine else BoxContainer.ALIGNMENT_BEGIN
	var bubble := PanelContainer.new()
	var sb := GuildTheme.box(Color(0.36, 0.28, 0.14, 0.95) if mine else Color(col.darkened(0.78), 0.95), Color(col, 0.55), 14, 10, 1)
	sb.shadow_size = 3
	if mine: sb.corner_radius_bottom_right = 3
	else: sb.corner_radius_bottom_left = 3
	bubble.add_theme_stylebox_override("panel", sb)
	bubble.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2)
	bubble.add_child(bv)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	hdr.add_child(GuildTheme.label(GuildTheme.NAMES.get(s, s), 14, col.lightened(0.2), "ExtraBold"))
	if to != "all" and to != "":
		hdr.add_child(GuildTheme.label("→ " + GuildTheme.NAMES.get(to, to), 13, GuildTheme.MUTED))
	var intent: String = m.get("intent", "")
	if intent in ["question", "done", "blocked", "review"]:
		hdr.add_child(GuildTheme.chip(intent, {"question": Color(1, 0.75, 0.3), "done": GuildTheme.OK, "blocked": GuildTheme.DANGER, "review": Color(0.6, 0.7, 1)}[intent], 11))
	bv.add_child(hdr)
	var body := Label.new()
	body.text = String(m.get("body", ""))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# an autowrapping Label has no width of its own: size it to the text, capped at ~80% of the panel
	var maxw := maxf(160.0, size.x * 0.8 - 24.0)
	body.custom_minimum_size.x = clampf(GuildTheme.font().get_string_size(body.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 4.0, 40.0, maxw)
	body.add_theme_font_size_override("font_size", 15)
	body.add_theme_color_override("font_color", GuildTheme.CREAM)
	bv.add_child(body)
	var ts: float = m.get("ts", 0.0)
	if ts > 0:
		var tl := GuildTheme.label(Time.get_time_string_from_unix_time(int(ts) + int(Time.get_time_zone_from_system().bias) * 60).substr(0, 5), 11, GuildTheme.MUTED)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bv.add_child(tl)
	wrap.add_child(bubble)
	_append(wrap)
	if typing == s: set_typing("")


## A real tool beat, compact: "⚔ Rinka edits auth.py". Consecutive beats of one agent replace each other.
func add_activity(e: Dictionary) -> void:
	var id: String = e.get("agent", "")
	if not GuildTheme.NAMES.has(id) or e.get("status", "") != "start": return
	var icon: String = {"scout": "📖 reads", "attack": "⚔ edits", "channel": "✦ runs", "test": "🧪 tests", "plan": "🗺 plans"}.get(e.get("type", ""), "")
	if icon == "": return
	var tgt := String(e.get("target", ""))
	if e.type in ["scout", "attack"]: tgt = tgt.get_file()
	var text := "%s %s %s" % [GuildTheme.NAMES[id], icon, tgt.substr(0, 60)]
	if last_activity.has(id) and is_instance_valid(last_activity[id]):
		last_activity[id].text = text
		return
	var l := GuildTheme.label(text, 13, Color(GuildTheme.COLORS[id], 0.85))
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size.x = 50
	last_activity[id] = l
	_append(l)


func system(text: String) -> void:
	var l := GuildTheme.label(text, 13, GuildTheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 50
	_append(l)


func set_typing(agent: String) -> void:
	typing = agent
	typing_l.text = ("%s is working…" % GuildTheme.NAMES.get(agent, agent)) if agent != "" else ""
	if agent != "": typing_l.add_theme_color_override("font_color", GuildTheme.COLORS.get(agent, GuildTheme.MUTED))


func _append(c: Control) -> void:
	list.add_child(c)
	while list.get_child_count() > 300: list.get_child(0).free()
	await get_tree().process_frame
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


func _process(_dt: float) -> void:
	if typing != "":
		typing_l.modulate.a = 0.55 + 0.45 * sin(Clock.t * 4.0)
