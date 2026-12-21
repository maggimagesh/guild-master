class_name Monster extends Node3D
## The quest, as a slime. Procedural (no third-party asset), toon-shaded, squash-and-stretch.
## HP honesty: the bar shows numbers only when a real plan exists (plan/progress events: done/total).
## Without one it is an indeterminate striped bar and nothing pretends to know how much work is left.

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 body : source_color = vec4(0.35, 0.8, 0.95, 1.0);
uniform vec4 shade : source_color = vec4(0.35, 0.4, 0.85, 1.0);
uniform float flash = 0.0;          // 1 = white hit flash
uniform vec4 glow : source_color = vec4(0.0);  // heal (green) / enrage (red) tint, alpha = strength
uniform float squash = 0.0;         // -1..1, driven from script
uniform float t = 0.0;
void vertex() {
	float wob = sin(t * 3.0 + VERTEX.y * 6.0) * 0.03;
	VERTEX.xz *= 1.0 + squash * 0.25 + wob;
	VERTEX.y *= 1.0 - squash * 0.3;
}
void fragment() {
	ALBEDO = body.rgb;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	EMISSION = mix(vec3(0.0), vec3(1.0), flash) + glow.rgb * glow.a;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION += vec3(0.7, 0.95, 1.0) * rim * 0.5;
}
void light() {
	float d = step(0.05, dot(NORMAL, LIGHT)) * ATTENUATION;
	DIFFUSE_LIGHT += mix(shade.rgb * 0.0, LIGHT_COLOR, d) * ALBEDO;
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += step(0.985, dot(NORMAL, h)) * LIGHT_COLOR * 0.45 * ATTENUATION;
}
"""

var mat: ShaderMaterial
var body: MeshInstance3D
var hp_back: MeshInstance3D
var hp_fill: MeshInstance3D
var hp_label: Label3D
var name_label: Label3D
var total := -1          # -1 = unknown (indeterminate)
var done := 0
var squash := 0.0
var squash_v := 0.0
var flash := 0.0
var glow := Color(0, 0, 0, 0)
var defeated := false
var hop_y := 0.0           # idle hops under gravity
var hop_v := 0.0
var next_hop := 1.0
var knock := 0.0           # knockback (spring back to rest)
var knock_v := 0.0
var enraged := false
var size := 1.0


func _init(title := "Quest", scale_ := 1.0) -> void:
	add_to_group("grass_actor")
	size = scale_
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	body = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.8
	s.height = 1.2
	s.radial_segments = 48
	s.rings = 24
	body.mesh = s
	body.material_override = mat
	body.position.y = 0.6
	add_child(body)
	var outline := ShaderMaterial.new()
	outline.shader = Toon.OUTLINE
	mat.next_pass = outline
	for x in [-0.25, 0.25]:   # eyes
		var e := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.09
		em.height = 0.22
		e.mesh = em
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.08, 0.06, 0.12)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		e.material_override = m
		e.position = Vector3(x, 0.25, 0.7)
		body.add_child(e)
	scale = Vector3.ONE * size
	name_label = _label(title, 2.05, 40, Color(1, 0.97, 0.88))
	hp_back = _bar(Color(0.12, 0.08, 0.12), 1.6)
	hp_fill = _bar(Color(0.95, 0.35, 0.4), 1.56)
	(hp_fill.material_override as StandardMaterial3D).render_priority = 2   # always drawn over its backing
	hp_label = _label("", 1.62, 28, Color(1, 1, 1))
	set_hp(-1, 0)


func _label(text: String, y: float, px: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = px
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = 10
	l.outline_modulate = Color(0.1, 0.06, 0.1)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position.y = y
	add_child(l)
	return l


func _bar(col: Color, w: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, 0.14)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true   # otherwise the HP fill's scale.x is ignored and the bar lies
	m.no_depth_test = true
	m.render_priority = 1
	mi.material_override = m
	mi.position.y = 1.85
	add_child(mi)
	return mi


## Real plan state only. total < 0 → unknown → indeterminate bar.
func set_hp(t: int, d: int) -> void:
	total = t
	done = clampi(d, 0, maxi(t, 0))
	if total <= 0:
		hp_label.text = "HP ?   (no plan reported)"
		hp_fill.scale.x = 1.0
	else:
		hp_label.text = "HP %d / %d" % [total - done, total]
		hp_fill.scale.x = maxf(0.001, float(total - done) / total)


func hit() -> void:
	flash = 1.0
	squash_v = 9.0
	knock_v = 3.2   # pushed back by the blow


func heal() -> void:    # failing tests: the problem got stronger
	glow = Color(0.3, 1.0, 0.45, 0.45)
	squash_v = -6.0


func enrage() -> void:   # the quest failed: stays red (it is not beaten)
	enraged = true
	glow = Color(1.0, 0.2, 0.15, 0.8)
	squash_v = 7.0


func defeat() -> void:
	defeated = true
	set_hp(total, total)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(size * 1.6, size * 0.05, size * 1.6), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): visible = false)
	var p := CPUParticles3D.new()   # poof
	p.one_shot = true
	p.amount = 60
	p.lifetime = 1.0
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 70
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -3, 0)
	var pm := SphereMesh.new()
	pm.radius = 0.06
	pm.height = 0.12
	p.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 0.95, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.6, 0.9, 1.0)
	m.emission_energy_multiplier = 2.0
	p.material_override = m
	p.position = global_position + Vector3(0, 0.6, 0)
	get_parent().add_child(p)
	p.top_level = true
	p.global_position = global_position + Vector3(0, 0.6, 0)
	p.emitting = true


func _process(dt: float) -> void:
	if defeated: return
	var t := Clock.t
	# spring for squash; idle bounce
	squash_v += (-squash * 60.0 - squash_v * 7.0) * dt
	squash += squash_v * dt
	flash = maxf(0.0, flash - dt * 4.0)
	glow.a = 0.7 if enraged else maxf(0.0, glow.a - dt * 0.6)
	# hop: launch, gravity, land with a squash; stretch while airborne
	if hop_y <= 0.0 and hop_v <= 0.0 and t > next_hop:
		hop_v = 2.6
		squash_v -= 4.0
		next_hop = t + randf_range(1.6, 3.0)
	hop_v -= 9.8 * dt
	hop_y += hop_v * dt
	if hop_y < 0.0:
		if hop_v < -1.0: squash_v += absf(hop_v) * 2.2   # landing impact
		hop_y = 0.0
		hop_v = 0.0
	knock_v += (-knock * 40.0 - knock_v * 8.0) * dt
	knock += knock_v * dt
	body.position = Vector3(0, 0.6 + hop_y, -knock)
	var air := clampf(hop_v * 0.04, -0.15, 0.15)
	mat.set_shader_parameter("squash", squash - air + sin(t * 2.4) * 0.03)
	mat.set_shader_parameter("flash", flash)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("t", t)
	if total <= 0:   # indeterminate: a neutral stripe sweeps the bar, so it never reads as a number
		hp_fill.scale.x = 0.25
		hp_fill.position.x = sin(t * 1.6) * 0.6
		(hp_fill.material_override as StandardMaterial3D).albedo_color = Color(0.72, 0.74, 0.86)
	else:
		(hp_fill.material_override as StandardMaterial3D).albedo_color = Color(0.95, 0.35, 0.4)
		hp_fill.position.x = -0.78 * (1.0 - hp_fill.scale.x)
