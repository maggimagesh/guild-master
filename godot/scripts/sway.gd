class_name Sway extends Node3D
## Secondary motion for capes, long hair and robes: a spring-damper pendulum. The piece hangs by gravity in the
## character's facing frame (whatever the body's animated tilt), swings back with forward speed, sideways with
## lateral speed / turning, and settles with a little breeze. Child meshes hang below this pivot.

var body: Node3D               # the character (for its facing)
var gain := 0.4                # radians of swing per m/s
var max_angle := 1.1
var stiffness := 28.0
var damping := 6.5
var phase := randf() * TAU
var ang := Vector2.ZERO        # x: back/forward swing, y: sideways
var vel := Vector2.ZERO
var last_pos := Vector3.INF
var last_v := Vector3.ZERO


func _process(dt: float) -> void:
	if dt <= 0.0 or body == null: return
	var p := global_position
	if last_pos == Vector3.INF: last_pos = p
	var v := (p - last_pos) / dt
	last_pos = p
	var acc := (v - last_v) / dt
	last_v = v
	var yaw := Basis(Vector3.UP, body.global_rotation.y)
	var lv := yaw.inverse() * v
	var la := yaw.inverse() * acc
	var target := Vector2(clampf(lv.z * gain + la.z * 0.015, -max_angle * 0.3, max_angle),
		clampf(-lv.x * gain - la.x * 0.015, -max_angle * 0.6, max_angle * 0.6))
	target += Vector2(sin(Clock.t * 1.3 + phase), sin(Clock.t * 0.9 + phase * 2.0)) * 0.025   # breeze
	vel += ((target - ang) * stiffness - vel * damping) * dt
	ang += vel * dt
	global_basis = yaw * Basis(Vector3.RIGHT, ang.x) * Basis(Vector3.BACK, ang.y)
