class_name Fx
## One-shot particle effects (CPUParticles3D: no GPU compile hitches, cheap at idle).
## Each is spawned by a real beat; nothing loops on its own.


static func _mat(col: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return m


static func _particles(root: Node, pos: Vector3, col: Color, amount: int, life: float, speed: Vector2, gravity: Vector3,
		size := 0.07, spread := 180.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.spread = spread
	p.direction = Vector3.UP
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = gravity
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	p.mesh = q
	p.material_override = _mat(col)
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## An edit landed: white-gold slash sparks on the monster.
static func hit(root: Node, pos: Vector3) -> void:
	_particles(root, pos, Color(1, 0.92, 0.6), 36, 0.45, Vector2(3, 6), Vector3(0, -6, 0), 0.06)
	_particles(root, pos, Color(1, 1, 1), 12, 0.25, Vector2(5, 8), Vector3.ZERO, 0.1)


## Failing tests: green sparkles rise from the monster (it heals).
static func heal(root: Node, pos: Vector3) -> void:
	_particles(root, pos, Color(0.45, 1, 0.55), 40, 1.4, Vector2(0.6, 1.6), Vector3(0, 1.2, 0), 0.08, 60)


## Victory confetti.
static func confetti(root: Node, pos: Vector3) -> void:
	for c in [Color(1, 0.4, 0.5), Color(1, 0.85, 0.3), Color(0.4, 0.8, 1), Color(0.6, 1, 0.5)]:
		_particles(root, pos, c, 30, 2.0, Vector2(4, 7), Vector3(0, -4, 0), 0.09, 50)


## A spell (successful command / passing test) flies from the caster to the target.
static func orb(root: Node, from: Vector3, to: Vector3, col := Color(0.6, 0.85, 1)) -> void:
	var o := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.24
	o.mesh = s
	var m := _mat(col, 4.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	o.material_override = m
	root.add_child(o)
	o.global_position = from
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.5
	light.omni_range = 2.0
	o.add_child(light)
	var tw := o.create_tween()
	tw.tween_property(o, "global_position", to, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _particles(root, to, col, 24, 0.5, Vector2(2, 4), Vector3.ZERO, 0.08); o.queue_free())


## Channeling (a command is running): a glowing rune circle under the caster until the result arrives.
static func circle(parent: Node3D, col := Color(0.55, 0.8, 1)) -> MeshInstance3D:
	var c := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.55
	t.outer_radius = 0.62
	t.rings = 48
	c.mesh = t
	c.scale = Vector3(1, 0.05, 1)
	c.position.y = 0.03
	c.material_override = _mat(col, 3.0)
	(c.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	parent.add_child(c)
	var inner := c.duplicate()
	inner.scale = Vector3(0.7, 1, 0.7)
	c.add_child(inner)
	return c
