class_name GuildUI extends Control
## Decision panels for the Guild Master (question, permission, approval, infirmary), toasts and the
## disconnect banner. They only collect input and emit it; the Director sends it to the backend, and the scene
## moves only when the backend's real state changes.

signal instruction(text: String, to: String)   # infirmary: follow-up for the party
signal dismissed                                # infirmary: leave the quest failed, back to the hall
signal answered(text: String, to: String)      # question gate
signal approved
signal rejected(text: String)
signal permitted(allow: bool)

var panel: PanelContainer
var box: VBoxContainer
var input: TextEdit
var status: Label
var toast_panel: PanelContainer
var toast_label: Label
var banner: PanelContainer
var gate := ""   # which decision panel is open: question | permission | approval | report (tests wait for it)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel = PanelContainer.new()
	toast_panel.add_theme_stylebox_override("panel", GuildTheme.box(GuildTheme.GLASS_LIGHT, GuildTheme.GOLD, 999, 10))
	toast_label = GuildTheme.label("", 18, GuildTheme.CREAM, "Bold")
	toast_panel.add_child(toast_label)
	toast_panel.modulate.a = 0.0
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_panel)
	banner = PanelContainer.new()
	banner.add_theme_stylebox_override("panel", GuildTheme.box(Color(0.25, 0.05, 0.08, 0.92), GuildTheme.DANGER, 14, 18, 2))
	var bv := VBoxContainer.new()
	bv.add_child(GuildTheme.heading("Connection to the Guild lost", 24))
	bv.add_child(GuildTheme.label("Nothing on screen is happening right now. Reconnecting…  (start it with ./run.sh or python3 guild.py)", 16))
	banner.add_child(bv)
	banner.visible = false
	add_child(banner)


func _process(_dt: float) -> void:
	toast_panel.position = Vector2((size.x - toast_panel.size.x) / 2.0, 84)
	banner.position = Vector2((size.x - banner.size.x) / 2.0, size.y * 0.42)
	if panel:
		panel.position = Vector2(size.x - panel.size.x - 24, clampf((size.y - panel.size.y) / 2.0, 80, 200))


func toast(text: String, danger := false) -> void:
	toast_label.text = text
	toast_label.add_theme_color_override("font_color", GuildTheme.DANGER.lightened(0.3) if danger else GuildTheme.CREAM)
	toast_panel.reset_size()
	var tw := create_tween()
	tw.tween_property(toast_panel, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.5)
	tw.tween_property(toast_panel, "modulate:a", 0.0, 0.6)


func set_disconnected(on: bool) -> void:
	banner.visible = on


func _open(title: String, accent := GuildTheme.GOLD, width := 560.0) -> void:
	close()
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GuildTheme.box(GuildTheme.GLASS, accent, 18, 22, 2))
	panel.custom_minimum_size.x = width
	add_child(panel)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(GuildTheme.heading(title, 26))
	var line := ColorRect.new()
	line.color = Color(accent, 0.5)
	line.custom_minimum_size = Vector2(0, 2)
	box.add_child(line)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.97, 0.97)
	var tw := create_tween().set_parallel()
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.2)


func _section(head: String, body: String, mono := false) -> void:
	if body.strip_edges() == "": return
	box.add_child(GuildTheme.label(head.to_upper(), 13, GuildTheme.GOLD_DIM.lightened(0.2), "Bold"))
	var b := Label.new()
	b.text = body
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = panel.custom_minimum_size.x - 48
	b.add_theme_font_size_override("font_size", 16 if mono else 17)
	b.add_theme_color_override("font_color", GuildTheme.CREAM)
	if mono:
		var p := PanelContainer.new()
		var sb := GuildTheme.box(Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), 8, 10, 0)
		sb.shadow_size = 0
		p.add_theme_stylebox_override("panel", sb)
		b.add_theme_color_override("font_color", Color(1, 0.85, 0.7))
		b.custom_minimum_size.x -= 20
		p.add_child(b)
		box.add_child(p)
	else:
		box.add_child(b)


func _input_box(placeholder: String, prefill := "", editable := true) -> void:
	input = TextEdit.new()
	input.placeholder_text = placeholder
	input.text = prefill
	input.editable = editable
	input.custom_minimum_size = Vector2(0, 96)
	input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	input.add_theme_font_size_override("font_size", 17)
	box.add_child(input)
	input.grab_focus.call_deferred()


func _buttons(spec: Array) -> void:   # [[label, callable, enabled, accent?]]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_END
	for s in spec:
		var b := Button.new()
		b.text = s[0]
		b.disabled = not s[2]
		b.custom_minimum_size = Vector2(150, 44)
		if s.size() > 3:
			var st := GuildTheme.box(Color(s[3], 0.35), s[3], 10, 10)
			st.shadow_size = 4
			b.add_theme_stylebox_override("normal", st)
		b.pressed.connect(s[1])
		row.add_child(b)
	box.add_child(row)
	status = GuildTheme.label("", 14, GuildTheme.MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = panel.custom_minimum_size.x - 48
	box.add_child(status)


func _text() -> String:
	return input.text.strip_edges() if input else ""


## Infirmary. `live` false = MOCK replay: nothing can be sent; the recorded instruction (if any) is shown as such.
func failure_report(sections: Array, party: Array, live: bool) -> void:
	_open("Failure report", GuildTheme.DANGER, 600)
	for s in sections: _section(s[0], s[1], s[0] in ["Last error", "Last test run"])
	_input_box("Tell the party what to do differently…" if live else "MOCK replay: nothing is sent from here.", "", live)
	var to: String = "all" if party.size() != 1 else party[0]
	_buttons([["Leave it failed", func(): dismissed.emit(), true],
		["Send & retry", func(): if _text() != "": instruction.emit(_text(), to), live, GuildTheme.GOLD]])
	if not live: status.text = "Replaying recorded sessions: buttons that would reach an agent are disabled."
	gate = "report"


## MOCK: show the instruction that was really sent in the recording, typed out.
func type_recorded(text: String) -> void:
	if input == null: return
	status.text = "Recorded instruction (really sent to the agent in this session):"
	input.text = ""
	for i in text.length():
		if input == null: return
		input.text += text[i]
		if i % 3 == 0: await get_tree().process_frame


func question_gate(asker: String, question: String, to: String) -> void:
	_open("✦ Telepathy from " + asker, Color(0.72, 0.6, 1.0))
	_section(asker + " asks", question)
	_input_box("Your answer…")
	_buttons([["Answer", func(): if _text() != "": answered.emit(_text(), to), true, Color(0.72, 0.6, 1.0)]])
	gate = "question"


func permission_gate(asker: String, command: String) -> void:
	_open("⚠ Permission needed", GuildTheme.DANGER)
	_section(asker + " wants to run", command, true)
	_section("Why you are asked", "It matches the risky-command list (delete, force-push, hard reset, drop…). It will not run unless you allow it; no answer in 10 minutes = denied.")
	_buttons([["Deny", func(): permitted.emit(false), true], ["Allow", func(): permitted.emit(true), true, GuildTheme.DANGER]])
	gate = "permission"


func approval_gate(summary: String, diffstat: String, undoable := true) -> void:
	_open("Approve the loot?", GuildTheme.OK, 600)
	_section("The party reports", summary)
	_section("Changes in your folder", diffstat if diffstat != "" else "No file changes were found.", true)
	if not undoable: _section("Note", "No snapshot of the folder was taken (too large, or demo mode): Reject cannot undo the changes.")
	_input_box("If you reject: what is still wrong? (empty = undo every change)")
	_buttons([["Reject", func(): rejected.emit(_text()), true], ["Approve", func(): approved.emit(), true, GuildTheme.OK]])
	gate = "approval"


func set_status(text: String) -> void:
	if status: status.text = text


func is_open() -> bool:
	return panel != null


func close() -> void:
	gate = ""
	if panel: panel.queue_free()
	panel = null
	input = null
	status = null
