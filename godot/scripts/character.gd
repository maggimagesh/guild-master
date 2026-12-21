class_name GuildCharacter extends Node3D
## One party member: a free VRoid anime model (tools/prep_vrm.py) on Godot's humanoid skeleton, anime-shaded
## (Toon.anime), animated by the Universal Animation Library clips retargeted to the same skeleton.

const VRM := "res://assets/generated/vrm/"
const UAL := "res://assets/vendor/quaternius_universal_animation_library/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
const LOOPS := ["Idle", "Idle_Talking", "Idle_Torch", "Walk", "Walk_Formal", "Jog_Fwd", "Sprint", "Dance", "Crouch_Idle",
	"Crouch_Fwd", "Sitting_Idle", "Sitting_Talking", "Spell_Simple_Idle", "Sword_Idle", "Push", "Driving", "Swim_Idle", "Swim_Fwd"]
const WALK_SPEED := 0.975   # m/s: the Walk clip's own root motion, so feet never slide
const JOG_SPEED := 5.357    # m/s of Jog_Fwd's root motion; played at JOG_RATE so speed and stride stay matched
const JOG_RATE := 0.6
const HERO_SCALE := 1.1     # VRoid bodies are ~1.5 m; heroic anime proportions read better at ~1.65 m
## state -> [clip, next state when a one-shot clip ends ("" = hold the last frame)]. Loops have no next.
const STATES := {
	"idle": ["Idle", null], "walk": ["Walk", null], "talk": ["Idle_Talking", null], "think": ["Idle", null],
	"scout": ["Interact", "scout"], "attack": ["Sword_Attack", "ready"], "ready": ["Sword_Idle", null],
	"channel": ["Spell_Simple_Enter", "channeling"], "channeling": ["Spell_Simple_Idle", null],
	"cast": ["Spell_Simple_Shoot", "idle"], "hurt": ["Hit_Chest", "idle"], "celebrate": ["Dance", null],
	"down": ["Death01", ""], "kneel": ["Fixing_Kneeling", "kneel"], "sit": ["Sitting_Idle", null],
	"sleep": ["Sitting_Idle", null], "wave": ["Interact", "idle"],
}
static var _library: AnimationLibrary

signal arrived

var state := "idle"
var path: PackedVector3Array = []
var after_walk := "idle"
var face_to := NAN
var speed := WALK_SPEED

var id: String
var display_name: String
var skeleton: Skeleton3D
var anim: AnimationPlayer
var face: MeshInstance3D       # the mesh carrying the face blend shapes (blink, joy, sorrow, mouth)
var face_keys := {}            # expression -> [blend shape indices] from the VRM sidecar
var _blink_at := 2.0
var _mouth := 0.0              # > 0 while a real message is on screen: the mouth moves
var mood := ""                 # "joy" | "sorrow" | ""


static func library() -> AnimationLibrary:
	if _library == null:
		var ual: Node = load(UAL).instantiate()
		_library = (ual.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library("")
		for n in LOOPS:
			if _library.has_animation(n):
				_library.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		ual.free()
	return _library


## spec: {id, name, model: VRoid sample name, looks: {material substring: recolour}, rim: Color, extras: [...]}
func _init(spec: Dictionary) -> void:
	id = spec.id
	name = spec.id
	display_name = spec.get("name", spec.id)
	var body: Node3D = load(VRM + spec.model + ".glb").instantiate()
	body.scale = Vector3.ONE * HERO_SCALE
	add_child(body)
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VRM + spec.model + ".json"))
	Toon.anime(body, side.get("shade", {}), spec.get("looks", {}), spec.get("rim", Color(1, 0.97, 0.92, 0.35)))
	face_keys = side.get("face", {})
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh and mi.mesh.get_blend_shape_count() > 20 and (face == null or mi.mesh.get_blend_shape_count() > face.mesh.get_blend_shape_count()):
			face = mi
	_springs(side.get("springs", []))
	for x in spec.get("extras", []): _extra(x)
	anim = AnimationPlayer.new()
	body.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library("", library())
	anim.animation_finished.connect(_on_clip_end)
	set_state("idle", 0.0)


## Hair, skirt and sleeve chains from the VRM's own spring-bone settings, on Godot's SpringBoneSimulator3D.
func _springs(chains: Array) -> void:
	if chains.is_empty() or not ClassDB.class_exists("SpringBoneSimulator3D"): return
	var sim = ClassDB.instantiate("SpringBoneSimulator3D")
	skeleton.add_child(sim)
	sim.setting_count = chains.size()
	for i in chains.size():
		var c: Dictionary = chains[i]
		var r := skeleton.find_bone(c.root)
		var e := skeleton.find_bone(c.end)
		if r < 0 or e < 0: continue
		sim.set_root_bone(i, r)
		sim.set_end_bone(i, e)
		sim.set_stiffness(i, clampf(float(c.stiffness) * 2.0, 0.4, 4.0))
		sim.set_drag(i, clampf(float(c.drag), 0.1, 0.9))
		sim.set_gravity(i, clampf(float(c.gravity), 0.0, 1.0))
		sim.set_radius(i, clampf(float(c.radius), 0.01, 0.08))


func _face(key: String, w: float) -> void:
	if face == null: return
	for i in face_keys.get(key, []):
		if int(i) < face.mesh.get_blend_shape_count(): face.set_blend_shape_value(int(i), w)


## The mouth moves while a real message is shown (seconds).
func speak(secs: float) -> void:
	_mouth = secs


## Put a prop (weapon, book) in a hand: follows the bone, toon-shaded like the body.
func hold(path: String, bone: String, rot_deg: Vector3, offset := Vector3.ZERO) -> Node3D:
	return hold_node(load(path).instantiate(), bone, rot_deg, offset)


func hold_node(w: Node3D, bone: String, rot_deg: Vector3, offset := Vector3.ZERO) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	if not w.has_meta("toon"): Toon.apply(w)
	w.rotation_degrees = rot_deg
	w.position = offset
	ba.add_child(w)
	return w


## Pieces the CC0 packs don't have, built from primitives on a bone (bone space: Y up, Z forward, X = left):
##   ["braid", bone, colour, [points…], r_start, r_end]   long braid / ponytail as a chain of tapered spheres
##   ["cone",  bone, colour, pos, rot_deg, [top_r, bottom_r, height], scale]   hair sheet, robe skirt, cape
##   ["box",   bone, colour, pos, rot_deg, size]          robe panel
##   ["torus", bone, colour, pos, rot_deg, [inner, outer], scale]   hem trim
const SWAY := {"UpperChest": [0.45, 1.2, 26.0], "Head": [0.25, 0.6, 30.0], "Hips": [0.1, 0.3, 40.0]}   # gain, max angle, stiffness
var _sways := {}

func _extra(x: Array) -> void:
	var ba := skeleton.get_node_or_null("extra_" + x[1]) as BoneAttachment3D
	if ba == null:
		ba = BoneAttachment3D.new()
		ba.name = "extra_" + x[1]
		ba.bone_name = x[1]
		skeleton.add_child(ba)
	var mat := Toon.material(x[2], null, true, Color(1, 1, 1, 0.25))
	match x[0]:
		"braid":   # a verlet rope pinned to the bone; spheres are its beads
			var src: Array = x[3]
			var rest: Array[Vector3] = []
			for i in 8:
				var t := float(i) / 7.0 * (src.size() - 1)
				var k := mini(int(t), src.size() - 2)
				rest.append((src[k] as Vector3).lerp(src[k + 1], t - k))
			var rope := Rope.new()
			add_child(rope)
			var beads: Array[Node3D] = []
			for i in 15:
				var r: float = lerpf(x[4], x[5], i / 14.0)
				var bead := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = r
				sm.height = r * 2.4
				sm.radial_segments = 12
				sm.rings = 6
				bead.mesh = sm
				bead.material_override = mat
				rope.add_child(bead)
				beads.append(bead)
			rope.setup(ba, self, rest, beads)
		"cone", "box", "torus":   # hanging cloth/hair: shares one spring pivot per bone
			var m := MeshInstance3D.new()
			if x[0] == "cone":
				var c := CylinderMesh.new()
				c.top_radius = x[5][0]
				c.bottom_radius = x[5][1]
				c.height = x[5][2]
				c.radial_segments = 24
				m.mesh = c
			elif x[0] == "box":
				var bx := BoxMesh.new()
				bx.size = x[5]
				m.mesh = bx
			else:
				var tm := TorusMesh.new()
				tm.inner_radius = x[5][0]
				tm.outer_radius = x[5][1]
				m.mesh = tm
			m.material_override = mat
			var sway: Sway = _sways.get(x[1])
			if sway == null:   # pivot at the top of the first piece on this bone: everything hangs from there
				sway = Sway.new()
				sway.body = self
				var cfg: Array = SWAY.get(x[1], [0.2, 0.5, 30.0])
				sway.gain = cfg[0]
				sway.max_angle = cfg[1]
				sway.stiffness = cfg[2]
				var top_y: float = x[3].y + (x[5][2] / 2.0 if x[0] == "cone" else 0.0)
				sway.position = Vector3(x[3].x, top_y, x[3].z)
				ba.add_child(sway)
				_sways[x[1]] = sway
			m.position = x[3] - sway.position
			m.rotation_degrees = x[4]
			if x.size() > 6: m.scale = x[6]
			sway.add_child(m)


## Enter a state of the machine. Walking is driven by walk_to(); other states play in place.
func set_state(s: String, blend := 0.25) -> void:
	if not STATES.has(s): s = "idle"
	state = s
	anim.play(STATES[s][0], blend, 1.0)
	mood = "joy" if s == "celebrate" else "sorrow" if s in ["hurt", "down"] else ""


func _on_clip_end(_clip: StringName) -> void:
	var nxt = STATES[state][1]
	if nxt == "": return                      # hold (e.g. collapsed)
	if nxt != null: set_state(nxt, 0.15 if nxt == state else 0.25)


## Walk along `points` (from Party.route), then enter `then` facing `facing` (radians, NAN = keep heading).
func walk_to(points: PackedVector3Array, then := "idle", facing := NAN, hurry := false) -> void:
	path = points
	after_walk = then
	face_to = facing
	if path.size():
		state = "walk"
		speed = JOG_SPEED * JOG_RATE if hurry else WALK_SPEED
		anim.play("Jog_Fwd" if hurry else "Walk", 0.2, JOG_RATE if hurry else 1.0)


func _process(dt: float) -> void:
	_blink_at -= dt
	var blink := 0.0
	if _blink_at < 0.12: blink = 1.0 - absf(_blink_at - 0.06) / 0.06
	if _blink_at < 0.0: _blink_at = randf_range(2.0, 5.0)
	_face("blink", clampf(blink, 0.0, 1.0) if mood != "joy" else 0.0)
	_face("joy", 0.9 if mood == "joy" else 0.0)
	_face("sorrow", 0.8 if mood == "sorrow" else 0.0)
	if _mouth > 0.0:
		_mouth -= dt
		_face("a", 0.5 + 0.5 * sin(Clock.t * 22.0) if _mouth > 0.0 else 0.0)
	if path.size():
		var to := path[0] - position
		to.y = 0
		var step := speed * dt
		if to.length() <= step:
			position = Vector3(path[0].x, position.y, path[0].z)
			path.remove_at(0)
			if path.is_empty():
				set_state(after_walk)
				arrived.emit()
		else:
			position += to.normalized() * step
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, dt * 8.0))
	elif not is_nan(face_to):
		rotation.y = lerp_angle(rotation.y, face_to, minf(1.0, dt * 6.0))
