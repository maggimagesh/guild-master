class_name Hud extends PanelContainer
## The quest card (top-left of the game): quest, where the party is, monster HP from a REAL plan only, each
## adventurer's current real beat, elapsed time, and cost/tokens only when the CLI reported them.

var title_l: Label
var where_l: Label
var state_box: HBoxContainer
var hp_bar: ProgressBar
var hp_l: Label
var rows := {}        # id -> {box, beat}
var foot_l: Label
var started := 0.0


func _ready() -> void:
	custom_minimum_size.x = 400
	position = Vector2(20, 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", GuildTheme.box(GuildTheme.GLASS, GuildTheme.GOLD_DIM, 16, 16))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	where_l = GuildTheme.label("GUILD HALL", 13, GuildTheme.MUTED, "Bold")
	where_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(where_l)
	state_box = HBoxContainer.new()
	top.add_child(state_box)
	title_l = GuildTheme.heading("Waiting for a quest", 22)
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_l.custom_minimum_size.x = 368
	v.add_child(title_l)
	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(368, 12)
	var bg := GuildTheme.box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 6, 0, 0)
	bg.shadow_size = 0
	var fill := GuildTheme.box(Color(0.95, 0.42, 0.4), Color(0, 0, 0, 0), 6, 0, 0)
	fill.shadow_size = 0
	hp_bar.add_theme_stylebox_override("background", bg)
	hp_bar.add_theme_stylebox_override("fill", fill)
	v.add_child(hp_bar)
	hp_l = GuildTheme.label("", 13, GuildTheme.MUTED)
	v.add_child(hp_l)
	for id in Party.ORDER:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.color = GuildTheme.COLORS[id]
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var n := GuildTheme.label(GuildTheme.NAMES[id], 16, GuildTheme.COLORS[id].lightened(0.15), "Bold")
		n.custom_minimum_size.x = 92
		row.add_child(n)
		var beat := GuildTheme.label("", 15, GuildTheme.CREAM)
		beat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		beat.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		beat.custom_minimum_size.x = 250
		row.add_child(beat)
		v.add_child(row)
		rows[id] = {"box": row, "beat": beat}
	foot_l = GuildTheme.label("Press N to post a quest", 13, GuildTheme.MUTED)
	v.add_child(foot_l)
	show_quest({})


func show_quest(q: Dictionary, where := "GUILD HALL") -> void:
	where_l.text = where
	for c in state_box.get_children(): c.queue_free()
	if q.is_empty():
		title_l.text = "Waiting for a quest"
		hp_bar.visible = false
		hp_l.text = ""
		for id in rows:
			rows[id].box.visible = true
			rows[id].beat.text = "resting in the hall"
		foot_l.text = "Press N to post a quest  ·  B quest board  ·  V party chat"
		return
	title_l.text = String(q.get("title", "Quest"))
	var st: String = q.get("state", "")
	if st != "":
		state_box.add_child(GuildTheme.chip(GuildTheme.STATE_LABEL.get(st, st), GuildTheme.STATE_COLOR.get(st, GuildTheme.MUTED)))
	var party: Array = q.get("party", [])
	var prov: Dictionary = q.get("providers", {})
	for id in rows:
		rows[id].box.visible = id in party
		if id in party and rows[id].beat.text in ["", "resting in the hall"]:
			rows[id].beat.text = "%s · ready" % String(prov.get(id, "claude" if id != "codex" else "codex")).capitalize()
	set_hp(int(q.get("steps_total", 0)), int(q.get("steps_done", 0)))


func set_where(where: String) -> void:
	where_l.text = where


## HP comes only from a real plan (TodoWrite, Codex todo list, the Guild's `progress: K/N`). Otherwise: unknown.
func set_hp(total: int, done: int) -> void:
	hp_bar.visible = true
	if total <= 0:
		hp_bar.max_value = 1
		hp_bar.value = 1
		hp_bar.modulate = Color(0.6, 0.55, 0.8, 0.6)
		hp_l.text = "Monster HP ?  — no plan reported yet"
	else:
		hp_bar.modulate = Color.WHITE
		hp_bar.max_value = total
		hp_bar.value = total - done
		hp_l.text = "Monster HP %d / %d  — %d of %d steps done" % [total - done, total, done, total]


func set_beat(id: String, text: String) -> void:
	if rows.has(id): rows[id].beat.text = text


func set_footer(text: String) -> void:
	foot_l.text = text
