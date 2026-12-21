class_name Settings extends Node
## Quality presets, idle frame-rate cap and compact mode. Saved in user://settings.cfg.
##   F2  cycle quality  Low → Medium → High        (CLI: -- --quality=low|medium|high)
##   K   compact mode: small always-on-top window in the bottom-right corner, for keeping an eye on the party
## Idle: when nothing has happened for IDLE_AFTER seconds the frame rate drops to IDLE_FPS (and to 10 while the
## window is unfocused); any real event, quest change or key press brings it back to full speed.

const PRESETS := {
	"low": {"msaa": Viewport.MSAA_DISABLED, "smaa": false, "scale": 0.75, "ssao": false, "vfog": false, "glow": false, "shadows": false, "fps": 60,
		"shadow_size": 2048, "soft": RenderingServer.SHADOW_QUALITY_HARD, "ssil": false},
	"medium": {"msaa": Viewport.MSAA_DISABLED, "smaa": true, "scale": 0.85, "ssao": false, "vfog": false, "glow": true, "shadows": true, "fps": 60,
		"shadow_size": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssil": false},
	"high": {"msaa": Viewport.MSAA_DISABLED, "smaa": true, "scale": 0.92, "ssao": true, "vfog": true, "glow": true, "shadows": true, "fps": 60,
		"shadow_size": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssil": true},
}
const ORDER := ["low", "medium", "high"]
const IDLE_AFTER := 8.0
const IDLE_FPS := 12
const PATH := "user://settings.cfg"

var quality := "high"
var compact := false
var last_activity := 0.0
var focused := true
var capture := false          # screenshot / test runs: never throttle
var env: Environment
var outdoors := false        # the field: no indoor bounce light / sunbeam fog
signal changed(text: String)


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK: quality = cfg.get_value("video", "quality", "high")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="): quality = a.trim_prefix("--quality=")
	if not PRESETS.has(quality): quality = "high"
	poke()
	if "--compact" in OS.get_cmdline_user_args(): toggle_compact.call_deferred()


func attach(e: Environment) -> void:
	env = e
	apply()


func apply() -> void:
	var p: Dictionary = PRESETS[quality]
	var vp := get_viewport()
	vp.msaa_3d = p.msaa
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if p.smaa else Viewport.SCREEN_SPACE_AA_DISABLED   # sharp edges, unlike FXAA; MSAA cost 25% on grass and leaves
	vp.scaling_3d_scale = p.scale
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(p.soft)
	if env:
		env.ssil_enabled = p.ssil and not outdoors     # indoor bounce light: warm wood and plaster colour the shadows
		env.ssao_enabled = p.ssao
		env.volumetric_fog_enabled = p.vfog and not outdoors
		env.volumetric_fog_density = 0.005             # indoors: visible sunbeams through the arched windows
		env.glow_enabled = p.glow
	for l: Light3D in get_tree().root.find_children("*", "Light3D", true, false):
		if l is DirectionalLight3D or l is SpotLight3D: l.shadow_enabled = p.shadows
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.save(PATH)


func cycle_quality() -> void:
	quality = ORDER[(ORDER.find(quality) + 1) % ORDER.size()]
	apply()
	changed.emit("Quality: " + quality.capitalize())


func toggle_compact() -> void:
	compact = not compact
	var w := get_window()
	var screen := DisplayServer.screen_get_usable_rect(w.current_screen)
	w.content_scale_size = Vector2i(1100, 620) if compact else Vector2i(1920, 1080)   # UI stays legible when small
	w.mode = Window.MODE_WINDOWED   # a maximized window ignores size changes
	w.always_on_top = compact
	if compact:
		w.size = Vector2i(640, 360)
		w.position = screen.position + screen.size - w.size - Vector2i(24, 24)
	else:
		w.size = Vector2i(1600, 900)
		w.position = screen.position + (screen.size - w.size) / 2
	changed.emit("Compact mode on (always on top)" if compact else "Compact mode off")


## Something real happened (event, quest change, input): run at full speed again.
func poke() -> void:
	last_activity = Time.get_ticks_msec() / 1000.0
	Engine.max_fps = 0 if capture else PRESETS[quality].fps


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: focused = false
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = true
		poke()


func _process(_dt: float) -> void:
	if capture: return
	var idle := Time.get_ticks_msec() / 1000.0 - last_activity > IDLE_AFTER
	var cap: int = 10 if not focused else (IDLE_FPS if idle else PRESETS[quality].fps)
	if Engine.max_fps != cap: Engine.max_fps = cap


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey or ev is InputEventMouseButton: poke()
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_F2: cycle_quality()
		if ev.keycode == KEY_K: toggle_compact()
