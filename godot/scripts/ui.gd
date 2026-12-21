class_name GuildUI extends CanvasLayer
## Parchment panels for the Guild Master's decisions. They only collect input and emit it;
## the Director sends it to the backend and the scene moves only when the backend's real state changes.

signal instruction(text: String, to: String)   # hospital: follow-up for the party
signal dismissed                                # hospital: leave the quest failed, back to the hall
signal answered(text: String, to: String)      # question gate
signal approved
signal rejected(text: String)
signal permitted(allow: bool)

const INK := Color(0.24, 0.14, 0.08)
var panel: PanelContainer
var box: VBoxContainer
var input: TextEdit
var status: Label
var toast_label: Label


func _ready() -> void:
	layer = 8
	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 22)
	toast_label.add_theme_color_override("font_color", Color(1, 0.96, 0.85))
	toast_label.add_theme_color_override("font_outline_color", Color(0.35, 0.05, 0.05))
	toast_label.add_theme_constant_override("outline_size", 10)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.position.y = 70
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.modulate.a = 0.0
	add_child(toast_label)


func toast(text: String) -> void:
	toast_label.text = text
	toast_label.size.x = 0
	toast_label.position.x = (get_viewport().get_visible_rect().size.x - toast_label.get_minimum_size().x) / 2
	var tw := create_tween()
	tw.tween_property(toast_label, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.5)
	tw.tween_property(toast_label, "modulate:a", 0.0, 0.6)


func _open(title: String, width := 760.0) -> void:
	close()
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.92, 0.78, 0.97)
	sb.border_color = Color(0.55, 0.36, 0.2)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 14
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size.x = width
	panel.position = Vector2(get_viewport().get_visible_rect().size.x - width - 40, 90)
	add_child(panel)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", Color(0.55, 0.12, 0.1))
	box.add_child(t)


func _section(head: String, body: String) -> void:
	if body.strip_edges() == "": return
	var h := Label.new()
	h.text = head.to_upper()
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", Color(0.5, 0.33, 0.18))
	box.add_child(h)
	var b := Label.new()
	b.text = body
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = panel.custom_minimum_size.x - 50
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", INK)
	box.add_child(b)


func _input_box(placeholder: String, prefill := "", editable := true) -> void:
	input = TextEdit.new()
	input.placeholder_text = placeholder
	input.text = prefill
	input.editable = editable
	input.custom_minimum_size = Vector2(0, 96)
	input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	input.add_theme_font_size_override("font_size", 18)
	box.add_child(input)


func _buttons(spec: Array) -> void:   # [[label, callable, enabled]]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for s in spec:
		var b := Button.new()
		b.text = s[0]
		b.disabled = not s[2]
		b.custom_minimum_size = Vector2(150, 42)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(s[1])
		row.add_child(b)
	box.add_child(row)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 15)
	status.add_theme_color_override("font_color", Color(0.4, 0.3, 0.2))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)


## Hospital. `live` false = MOCK replay: nothing can be sent; the recorded instruction (if any) is shown as such.
func failure_report(sections: Array, party: Array, live: bool) -> void:
	_open("Failure report")
	for s in sections: _section(s[0], s[1])
	_section("Your instruction", "")
	_input_box("Tell the party what to do differently…" if live else "MOCK replay: nothing is sent from here.", "", live)
	var to: String = "all" if party.size() != 1 else party[0]
	_buttons([["Send instruction", func(): if input.text.strip_edges() != "": instruction.emit(input.text.strip_edges(), to), live],
		["Leave it failed", func(): dismissed.emit(), true]])
	if not live: status.text = "Replaying recorded sessions: buttons that would reach an agent are disabled."


## MOCK: show the instruction that was really sent in the recording, typed out.
func type_recorded(text: String) -> void:
	if input == null: return
	status.text = "Recorded instruction (really sent to the agent in this session):"
	input.text = ""
	for i in text.length():
		input.text += text[i]
		if i % 3 == 0: await get_tree().process_frame


func question_gate(asker: String, question: String, to: String) -> void:
	_open("The party waits at the gate")
	_section(asker + " asks", question)
	_input_box("Your answer…")
	_buttons([["Answer", func(): if input.text.strip_edges() != "": answered.emit(input.text.strip_edges(), to), true]])


func permission_gate(asker: String, command: String) -> void:
	_open("Permission needed")
	_section(asker + " wants to run", command)
	_section("Why you are asked", "It matches the risky-command list (delete, force-push, hard reset, drop…). It will not run unless you allow it; no answer in 10 minutes = denied.")
	_buttons([["Allow", func(): permitted.emit(true), true], ["Deny", func(): permitted.emit(false), true]])


func approval_gate(summary: String, diffstat: String) -> void:
	_open("Approve the loot?")
	_section("The party reports", summary)
	_section("Changes", diffstat)
	_input_box("If you reject: what is still wrong? (optional)")
	_buttons([["Approve", func(): approved.emit(), true], ["Reject", func(): rejected.emit(input.text.strip_edges()), true]])


func set_status(text: String) -> void:
	if status: status.text = text


func close() -> void:
	if panel: panel.queue_free()
	panel = null
	input = null
	status = null
