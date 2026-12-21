class_name GuildCharacter extends Node3D
## One party member: a Quaternius base body + rigged hair/outfit parts on the same 65-bone skeleton,
## toon-shaded, animated by the Universal Animation Library clips.

const UBC := "res://assets/vendor/quaternius_universal_base_characters/Universal Base Characters[Standard]/"
const UAL := "res://assets/vendor/quaternius_universal_animation_library/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
const LOOPS := ["Idle", "Idle_Talking", "Idle_Torch", "Walk", "Walk_Formal", "Jog_Fwd", "Sprint", "Dance", "Crouch_Idle",
	"Crouch_Fwd", "Sitting_Idle", "Sitting_Talking", "Spell_Simple_Idle", "Sword_Idle", "Push", "Driving", "Swim_Idle", "Swim_Fwd"]
const WALK_SPEED := 0.975   # m/s: the Walk clip's own root motion (measured from UAL1_Standard_RM), so feet never slide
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
	"sleep": ["Sitting_Idle", null],
}
static var _library: AnimationLibrary

signal arrived

var state := "idle"
var path: PackedVector3Array = []
var after_walk := "idle"
var face_to := NAN
var speed := WALK_SPEED

var id: String
var skeleton: Skeleton3D
var anim: AnimationPlayer


static func library() -> AnimationLibrary:
	if _library == null:
		var ual: Node = load(UAL).instantiate()
		_library = (ual.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library("")
		for n in LOOPS:
			if _library.has_animation(n):
				_library.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		ual.free()
	return _library


## spec: {id, body: "Female"|"Male", parts: [res paths of rigged gltf parts], tints: {material/mesh substring: Color}, rim: Color}
func _init(spec: Dictionary) -> void:
	id = spec.id
	name = spec.id
	var body: Node3D = load(UBC + "Base Characters/Godot - UE/Superhero_%s_FullBody.gltf" % spec.body).instantiate()
	add_child(body)
	skeleton = body.find_child("Skeleton3D", true, false)
	var skin_mesh: MeshInstance3D = null   # the base body = the largest mesh before any part is attached
	for mi: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
		if skin_mesh == null or mi.mesh.get_faces().size() > skin_mesh.mesh.get_faces().size(): skin_mesh = mi
	for path in spec.get("parts", []):
		attach(path)
	if spec.get("parts", []).size() > 1:   # dressed: the outfit replaces everything below the neck
		strip(skin_mesh, ["head", "neck_01", "neck_02"])
	var skins := {}
	for k in spec.get("skin", {}):
		var t := Toon.skin(spec.skin[k])
		if t: skins[k] = t
	Toon.apply(self, spec.get("tints", {}), ["Eye"], spec.get("rim", Color(1, 0.9, 0.8, 0.35)), spec.get("flat", {}), skins)
	for x in spec.get("extras", []): _extra(x)
	anim = AnimationPlayer.new()
	body.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library("", library())
	anim.animation_finished.connect(_on_clip_end)
	set_state("idle", 0.0)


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


## Move every mesh of a separately-rigged part onto this character's skeleton (same bone names and order).
func attach(path: String) -> void:
	var part: Node = load(path).instantiate()
	for mi: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		mi.owner = null
		mi.get_parent().remove_child(mi)
		skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
	part.free()


## Keep only the triangles of a skinned mesh whose vertices are mostly weighted to `keep` bones (no clipping
## through clothes, nothing hidden by shader tricks).
func strip(mi: MeshInstance3D, keep: Array) -> void:
	var src := mi.mesh as ArrayMesh
	var skin := mi.skin
	var keep_bind := {}
	for b in skin.get_bind_count():
		var bname := String(skin.get_bind_name(b)) if skin.get_bind_name(b) != &"" else skeleton.get_bone_name(skin.get_bind_bone(b))
		if bname.to_lower() in keep: keep_bind[b] = true
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var ok := true
			for k in 3:
				var v := idx[t + k]
				var w := 0.0
				for j in per:
					if keep_bind.has(bones[v * per + j]): w += weights[v * per + j]
				if w < 0.5: ok = false
			if ok: kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
		arr[Mesh.ARRAY_INDEX] = kept
		for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]: arr[c] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		out.surface_set_material(si, src.surface_get_material(si))
	mi.mesh = out


## Enter a state of the machine. Walking is driven by walk_to(); other states play in place.
func set_state(s: String, blend := 0.25) -> void:
	if not STATES.has(s): s = "idle"
	state = s
	anim.play(STATES[s][0], blend, 1.0)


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
