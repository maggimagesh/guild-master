class_name GuildTheme
## One look for every 2D element: dark night-blue glass, thin gold trim, warm cream text, rounded corners,
## M PLUS Rounded 1c (OFL). Party colours are shared by the HUD, the chat panel and the bubbles.

const GOLD := Color(0.93, 0.78, 0.45)
const GOLD_DIM := Color(0.62, 0.5, 0.3)
const CREAM := Color(0.98, 0.95, 0.88)
const MUTED := Color(0.72, 0.74, 0.82)
const GLASS := Color(0.07, 0.09, 0.16, 0.86)
const GLASS_LIGHT := Color(0.13, 0.16, 0.27, 0.92)
const DANGER := Color(0.95, 0.38, 0.36)
const OK := Color(0.45, 0.9, 0.6)
const COLORS := {"claude-a": Color(1.0, 0.45, 0.38), "claude-b": Color(0.74, 0.62, 1.0), "codex": Color(0.35, 0.85, 0.72),
	"master": Color(0.98, 0.82, 0.45), "system": Color(0.7, 0.72, 0.8)}
const NAMES := {"claude-a": "Seraphine", "claude-b": "Yukari", "codex": "Rinka", "master": "Guild Master", "system": "Guild"}
const TITLES := {"claude-a": "Crimson Knight", "claude-b": "Archmage", "codex": "Ranger"}
const STATE_LABEL := {"posted": "Posted", "in_progress": "On the hunt", "awaiting_master": "Needs you",
	"awaiting_permission": "Permission", "awaiting_approval": "Awaiting approval", "approved": "Approved",
	"rejected": "Rejected", "failed": "Failed"}
const STATE_COLOR := {"in_progress": Color(0.45, 0.75, 1.0), "awaiting_master": Color(1.0, 0.75, 0.3),
	"awaiting_permission": Color(1.0, 0.45, 0.4), "awaiting_approval": Color(0.98, 0.85, 0.4),
	"approved": Color(0.45, 0.9, 0.6), "rejected": Color(0.7, 0.7, 0.75), "failed": Color(0.95, 0.4, 0.4)}

static var _theme: Theme


static func font(weight := "Medium") -> Font:
	var path := "res://assets/fonts/MPLUSRounded1c-%s.ttf" % weight
	return load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font


static func box(bg := GLASS, border := GOLD_DIM, radius := 14, pad := 14, bw := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.anti_aliasing = true
	return sb


static func get_theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", CREAM)
	t.set_stylebox("panel", "PanelContainer", box())
	t.set_stylebox("panel", "Panel", box())
	# buttons: gold-rimmed glass, brighter on hover, filled gold when pressed
	var normal := box(GLASS_LIGHT, GOLD_DIM, 10, 10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.shadow_size = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = GOLD
	hover.bg_color = Color(0.2, 0.22, 0.36, 0.95)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.55, 0.43, 0.22, 0.95)
	pressed.border_color = GOLD
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.1, 0.11, 0.16, 0.7)
	disabled.border_color = Color(0.3, 0.3, 0.35)
	for b in ["Button", "OptionButton", "CheckButton", "CheckBox", "MenuButton"]:
		t.set_stylebox("normal", b, normal)
		t.set_stylebox("hover", b, hover)
		t.set_stylebox("pressed", b, pressed)
		t.set_stylebox("hover_pressed", b, pressed)
		t.set_stylebox("disabled", b, disabled)
		t.set_stylebox("focus", b, StyleBoxEmpty.new())
		t.set_color("font_color", b, CREAM)
		t.set_color("font_hover_color", b, Color(1, 1, 1))
		t.set_color("font_pressed_color", b, Color(1, 0.98, 0.9))
		t.set_color("font_disabled_color", b, Color(0.5, 0.5, 0.55))
		t.set_font("font", b, font("Bold"))
	for b in ["CheckBox", "CheckButton"]:
		var flat := box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8, 6, 0)
		flat.shadow_size = 0
		t.set_stylebox("normal", b, flat)
		t.set_stylebox("pressed", b, flat)
		t.set_stylebox("hover", b, flat)
		t.set_stylebox("hover_pressed", b, flat)
	# text inputs
	var field := box(Color(0.03, 0.04, 0.08, 0.85), Color(0.35, 0.33, 0.42), 10, 10)
	field.shadow_size = 0
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = GOLD
	for b in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", b, field)
		t.set_stylebox("focus", b, field_focus)
		t.set_stylebox("read_only", b, field)
		t.set_color("font_color", b, CREAM)
		t.set_color("font_placeholder_color", b, Color(0.55, 0.56, 0.64))
		t.set_color("caret_color", b, GOLD)
		t.set_color("selection_color", b, Color(0.55, 0.43, 0.22, 0.6))
	t.set_stylebox("panel", "PopupMenu", box(GLASS_LIGHT, GOLD_DIM, 8, 6))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_stylebox("hover", "PopupMenu", box(Color(0.25, 0.22, 0.32), Color(0, 0, 0, 0), 6, 4, 0))
	# scrollbars: slim gold thumbs
	var grab := box(Color(GOLD_DIM, 0.7), Color(0, 0, 0, 0), 4, 2, 0)
	grab.shadow_size = 0
	var track := box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 4, 2, 0)
	track.shadow_size = 0
	for s in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("grabber", s, grab)
		t.set_stylebox("grabber_highlight", s, grab)
		t.set_stylebox("grabber_pressed", s, grab)
		t.set_stylebox("scroll", s, track)
	t.set_color("default_color", "RichTextLabel", CREAM)
	t.set_font("normal_font", "RichTextLabel", font())
	t.set_font("bold_font", "RichTextLabel", font("Bold"))
	t.set_stylebox("panel", "TooltipPanel", box(GLASS_LIGHT, GOLD_DIM, 8, 8))
	_theme = t
	return t


static func label(text := "", size := 18, color := CREAM, weight := "Medium") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if weight != "Medium": l.add_theme_font_override("font", font(weight))
	return l


static func heading(text: String, size := 26) -> Label:
	var l := label(text, size, GOLD, "ExtraBold")
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	return l


## A small rounded chip: a state or provider badge.
static func chip(text: String, color: Color, size := 14) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(Color(color, 0.18), Color(color, 0.85), 999, 4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.shadow_size = 0
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(label(text, size, color.lightened(0.25), "Bold"))
	return p
