class_name Bubbles extends Control
## Speech, thought and telepathy bubbles: crisp 2D panels that follow a character's head on screen.
## Text is always the agent's real words (a message or its thinking); "…" when the CLI sends no text.

const MAX_CHARS := 220
var cam: Camera3D
var live: Array = []   # [{panel, actor, until, offset}]


func _init(camera: Camera3D) -> void:
	cam = camera
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## kind: speech | thought | telepathy | shout
func say(actor: Node3D, who: String, text: String, kind := "speech", secs := 5.0) -> void:
	for b in live.filter(func(b): return b.actor == actor):   # one bubble per character
		b.panel.queue_free()
	live = live.filter(func(b): return b.actor != actor)
	text = text.strip_edges()
	if text.length() > MAX_CHARS: text = text.substr(0, MAX_CHARS - 1) + "…"
	var p := PanelContainer.new()
	var col: Color = GuildTheme.COLORS.get(who, GuildTheme.CREAM)
	var bg := Color(1, 0.99, 0.96, 0.96)
	var ink := Color(0.14, 0.12, 0.18)
	match kind:
		"thought":
			bg = Color(0.9, 0.92, 1.0, 0.9)
			ink = Color(0.25, 0.25, 0.38)
		"telepathy":
			bg = Color(0.32, 0.22, 0.55, 0.92)
			ink = Color(0.97, 0.93, 1.0)
		"shout":
			bg = Color(1, 0.93, 0.88, 0.97)
	var sb := GuildTheme.box(bg, col, 18 if kind != "thought" else 26, 12, 3)
	sb.shadow_size = 8
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var name_l := GuildTheme.label(GuildTheme.NAMES.get(who, who) + ("  💭" if kind == "thought" else "  ✦ telepathy" if kind == "telepathy" else ""), 14, col.darkened(0.25) if kind != "telepathy" else col.lightened(0.3), "ExtraBold")
	v.add_child(name_l)
	var body := Label.new()
	body.text = text if text != "" else "…"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = clampf(text.length() * 7.5, 120, 340)
	body.add_theme_font_size_override("font_size", 17)
	body.add_theme_color_override("font_color", ink)
	if kind == "thought": body.add_theme_font_override("font", GuildTheme.font("Medium"))
	v.add_child(body)
	p.modulate.a = 0.0
	add_child(p)
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	live.append({"panel": p, "actor": actor, "until": Clock.t + secs})


func clear() -> void:
	for b in live: b.panel.queue_free()
	live = []


func _process(_dt: float) -> void:
	var keep: Array = []
	for b in live:
		var p: PanelContainer = b.panel
		if not is_instance_valid(p) or not is_instance_valid(b.actor): continue
		if Clock.t > b.until:
			var tw := p.create_tween()
			tw.tween_property(p, "modulate:a", 0.0, 0.3)
			tw.tween_callback(p.queue_free)
			continue
		var head: Vector3 = (b.actor as Node3D).global_position + Vector3(0, 2.05, 0)
		var vis: bool = b.actor.is_visible_in_tree() and not cam.is_position_behind(head)
		p.visible = vis
		if vis:
			var s := cam.unproject_position(head)
			var sz := p.get_combined_minimum_size()
			p.position = (s - Vector2(sz.x / 2.0, sz.y + 6)).clamp(Vector2(8, 8), size - sz - Vector2(8, 8))
		keep.append(b)
	live = keep
