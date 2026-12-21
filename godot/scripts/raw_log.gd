class_name RawLog extends CanvasLayer
## One-key drawer (L or `) with the real output behind every scene beat: each normalized event plus the raw CLI
## line its raw_ref points at. In MOCK mode the raw lines come from sessions/*.raw.jsonl.

const MAX_LINES := 400
var panel: PanelContainer
var text: RichTextLabel
var raw_files := {}   # source file name -> PackedStringArray of raw lines
var open := false
var live_host := ""      # set in live mode: raw lines are pulled from GET /api/quests/N/raw
var live_port := 7420
var follow := {}         # quest id -> last raw line number shown
var req: HTTPRequest
var req_qid := -1


func _ready() -> void:
	layer = 10
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.06, 0.92)
	sb.border_color = Color(0.75, 0.6, 0.35)
	sb.border_width_top = 2
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_left = 0
	panel.anchor_right = 1
	panel.anchor_top = 1
	panel.anchor_bottom = 1
	panel.offset_top = 0
	add_child(panel)
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.scroll_following = true
	text.selection_enabled = true
	text.add_theme_font_size_override("normal_font_size", 15)
	text.add_theme_font_override("normal_font", SystemFont.new())
	(text.get_theme_font("normal_font") as SystemFont).font_names = ["monospace"]
	panel.add_child(text)
	text.append_text("[color=#c9a24d]RAW LOG[/color] — real agent output. L / ` to close.\n")


func _process(_dt: float) -> void:
	if live_host == "" or req == null or req.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED: return
	if Engine.get_process_frames() % 60 != 0: return   # ~1 request/s at most, only while quests are followed
	for qid in follow:
		req_qid = qid
		req.request("http://%s:%d/api/quests/%d/raw?after=%d" % [live_host, live_port, qid, follow[qid]])
		return


func start_live(h: String, p: int) -> void:
	live_host = h
	live_port = p
	req = HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(_on_raw)


func _on_raw(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200: return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary: return
	for l in d.lines:
		text.append_text("        [color=#5c6070]quest-%d:%d %s  %s[/color]\n" % [req_qid, l.n, l.get("agent", ""), _esc(String(l.line).substr(0, 220))])
	if d.lines.size(): follow[req_qid] = int(d.lines[-1].n)


## Load raw recordings so raw_ref "<file>:<line>" can be resolved.
func add_raw_source(path: String) -> void:
	raw_files[path.get_file()] = FileAccess.get_file_as_string(path).split("\n", false)


func log_event(e: Dictionary) -> void:
	if live_host != "" and e.get("quest_id") != null and not follow.has(int(e.quest_id)):
		follow[int(e.quest_id)] = 0
	var col: String = {"fail": "#ff6b6b", "failure": "#ff6b6b", "pass": "#7bdc7b", "success": "#7bdc7b", "unknown": "#9a9a9a"}.get(e.get("status"), "#e8dcc0")
	text.append_text("[color=#8a8fa8]%7.2f[/color] [color=#c9a24d]%-8s[/color] [color=%s]%-8s %-7s[/color] %s\n" % [
		float(e.get("t", 0)), e.get("agent", ""), col, e.get("type", ""), e.get("status", ""), _esc(e.get("summary", ""))])
	var ref := str(e.get("raw_ref", ""))   # live: a line number; MOCK: "<file>:<line>"
	var parts := ref.rsplit(":", true, 1)
	if parts.size() == 2 and raw_files.has(parts[0]):
		var lines: PackedStringArray = raw_files[parts[0]]
		var n := int(parts[1]) - 1
		if n >= 0 and n < lines.size():
			var rec = JSON.parse_string(lines[n])
			var raw: String = rec.line if rec is Dictionary else lines[n]
			text.append_text("        [color=#5c6070]%s  %s[/color]\n" % [ref, _esc(raw.substr(0, 220))])
	if text.get_paragraph_count() > MAX_LINES:
		text.remove_paragraph(0)


func note(s: String) -> void:
	text.append_text("[color=#9a9a9a]— %s[/color]\n" % _esc(s))


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")


func toggle() -> void:
	open = not open
	var h := get_viewport().get_visible_rect().size.y * 0.42
	create_tween().tween_property(panel, "offset_top", -h if open else 0.0, 0.18)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode in [KEY_L, KEY_QUOTELEFT]:
		toggle()
