class_name CamDirector extends Node
## Cinematic camera. Modes (C cycles):
##   auto     — cuts to whoever acts in a real beat (actor + monster framed), holds ≥ MIN_HOLD s, glides between
##              shots, drifts back to the location's wide shot after QUIET s without beats
##   orbit    — free: drag with the left mouse button, wheel to zoom, around the current target
##   overview — calm, high, wide view of the whole location (good for leaving the window open)

const MIN_HOLD := 2.2
const QUIET := 6.0
const MODES := ["auto", "orbit", "overview"]

var cam: Camera3D
var mode := "auto"
var locked := false              # --cam inspection shots
var base_pos := Vector3.ZERO     # the location's wide shot
var base_target := Vector3.ZERO
var center := Vector3.ZERO       # what an actor is framed against (the monster in the field)
var pos := Vector3.ZERO          # desired camera
var target := Vector3.ZERO
var cur_target := Vector3.ZERO
var shot_at := -100.0
var last_beat := -100.0
var orbit_yaw := 0.0
var orbit_pitch := 0.35
var orbit_dist := 9.0
var dragging := false
var shake_amt := 0.0


## Screen shake (a landed hit): decays in ~0.3 s.
func shake(amount: float) -> void:
	shake_amt = maxf(shake_amt, amount)


func _init(c: Camera3D) -> void:
	cam = c


## Hard cut to a location's wide shot (scene changes happen behind the white-out).
func cut(p: Vector3, t: Vector3, framing_center: Vector3) -> void:
	base_pos = p
	base_target = t
	center = framing_center
	pos = p
	target = t
	cur_target = t
	if not locked: cam.look_at_from_position(p, t)
	var off := p - t
	orbit_yaw = atan2(off.x, off.z)
	orbit_dist = off.length()


## A real beat: frame the actor against the centre (monster), over the shoulder.
func focus(actor: Node3D, kind := "beat") -> void:
	last_beat = now()
	if mode != "auto" or now() - shot_at < MIN_HOLD and kind == "beat": return
	shot_at = now()
	var a := actor.global_position
	if actor is GuildCharacter and actor.path.size(): a = actor.path[-1]   # frame where they are going, not where they start
	var f := center - a
	f.y = 0
	if f.length() < 0.5: f = (base_target - base_pos) * Vector3(1, 0, 1)
	f = f.normalized()
	var right := f.cross(Vector3.UP).normalized()
	if (base_pos - a).dot(right) < 0: right = -right   # stay on the base camera's side (no axis jumps)
	match kind:
		"hero":   # victory / defeat close-up from the front, slightly low
			pos = a + f * 2.4 + right * 0.9 + Vector3.UP * 1.25
			target = a + Vector3.UP * 1.25
		_:
			pos = a - f * 2.8 + right * 1.6 + Vector3.UP * 1.7
			target = a.lerp(center, 0.4) + Vector3.UP * 1.0


func now() -> float:
	return Clock.t


func cycle() -> void:
	mode = MODES[(MODES.find(mode) + 1) % MODES.size()]
	if mode == "auto":
		pos = base_pos
		target = base_target


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_C:
		cycle()
	if mode != "orbit": return
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT: dragging = ev.pressed
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: orbit_dist = maxf(2.5, orbit_dist * 0.9)
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: orbit_dist = minf(30.0, orbit_dist * 1.1)
	if ev is InputEventMouseMotion and dragging:
		orbit_yaw -= ev.relative.x * 0.006
		orbit_pitch = clampf(orbit_pitch + ev.relative.y * 0.004, 0.05, 1.3)


func _process(dt: float) -> void:
	if locked: return
	match mode:
		"auto":
			if now() - last_beat > QUIET and now() - shot_at > MIN_HOLD:
				pos = base_pos
				target = base_target
		"orbit":
			target = base_target
			pos = target + Vector3(sin(orbit_yaw) * cos(orbit_pitch), sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch)) * orbit_dist
		"overview":
			var c := base_target
			pos = c + (base_pos - base_target).normalized() * Vector3(1, 0, 1) * 9.0 + Vector3.UP * 7.5
			target = c
	var k := minf(1.0, dt * (2.2 if mode == "auto" else 6.0))
	cam.global_position = cam.global_position.lerp(pos, k)
	cur_target = cur_target.lerp(target, k)
	if not cam.global_position.is_equal_approx(cur_target):
		cam.look_at(cur_target, Vector3.UP)
	if shake_amt > 0.001:
		cam.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake_amt
		shake_amt *= pow(0.0005, dt)
