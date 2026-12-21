class_name Party extends Node3D
## The three adventurers, where they stand, and how real events move them. Each event changes exactly one
## character's state; unknown event types change nothing (the scene stays neutral).

## Designs follow the original 2D art (static/art/claude-a.png, claude-b.png, codex.png, master.png): free VRoid
## anime models (CREDITS.md) whose own outfits are recoloured to the art's palette in the shader (Toon.anime).
const CAST := {
	"claude-a": {"id": "claude-a", "name": "Seraphine", "model": "AvatarSample_F",   # red braid, crimson + brown leather, sword
		"looks": {"_HAIR": {"tint": Color(1.0, 0.36, 0.2), "shade": Color(0.78, 0.5, 0.55)}, "Onepice": {"hue": 0.44, "val": 0.55, "sat": 1.0, "emission": 0.6},
			"Body_00_SKIN": {"hue": 0.44, "hue_sel": Vector2(0.6, 0.16), "val": 0.4, "sat": 0.85}, "Shoes": {"hue": 0.44, "val": 0.55}},
		"rim": Color(1.0, 0.88, 0.82, 0.4), "weapon": ["Sword_Bronze", "RightHand", Vector3(-120, 0, 0)],
		"extras": [["braid", "Head", Color(0.95, 0.33, 0.17), [Vector3(-0.08, -0.02, -0.02), Vector3(-0.13, -0.18, -0.06), Vector3(-0.13, -0.4, -0.08), Vector3(-0.11, -0.62, -0.07)], 0.045, 0.022]]},
	"claude-b": {"id": "claude-b", "name": "Yukari", "model": "AvatarSample_G",      # long lavender hair, white + violet robe, glowing tome
		"looks": {"_HAIR": {"tint": Color(0.84, 0.74, 1.0), "sat": 0.35, "shade": Color(0.78, 0.72, 0.95)}, "Onepice": {"hue": -0.14, "sat": 1.35},
			"Shoes": {"hue": -0.14, "sat": 1.2}, "EyeIris": {"hue": 0.1}},
		"rim": Color(0.92, 0.88, 1.0, 0.45), "weapon": ["Book_7", "LeftHand", Vector3(0, 0, 90)], "glow": Color(0.3, 0.95, 0.9)},
	"codex": {"id": "codex", "name": "Rinka", "model": "AvatarSample_E",             # dark-teal hair, green ranger, brown boots, bow
		"looks": {"_HAIR_01": {"tint": Color(0.16, 0.5, 0.48)}, "_HAIR_02": {"tint": Color(0.16, 0.5, 0.48)}, "HairBack": {"tint": Color(0.16, 0.5, 0.48)},
			"Onepice": {"hue": 0.03, "sat": 1.15, "val": 0.88}},
		"rim": Color(0.88, 1.0, 0.85, 0.4), "weapon": ["bow", "LeftHand", Vector3(0, 0, 0)],
		"extras": [["braid", "Head", Color(0.06, 0.34, 0.33), [Vector3(0, 0.15, -0.07), Vector3(0, 0.12, -0.17), Vector3(0, -0.08, -0.22), Vector3(0, -0.32, -0.2)], 0.05, 0.022]]},
}
## The Guild Master (you): grey hair, dark-green coat. An avatar, not an agent: no signal drives him.
const MASTER := {"id": "master", "name": "Guild Master", "model": "HairSample_Male",
	"looks": {"_HAIR": {"replace": 1.0, "tint": Color(0.6, 0.6, 0.58)}, "FaceBrow": {"replace": 1.0, "tint": Color(0.55, 0.55, 0.53)},
		"Tops": {"replace": 1.0, "tint": Color(0.2, 0.34, 0.21), "shade": Color(0.6, 0.7, 0.75)}, "Bottoms": {"val": 0.85}},
	"rim": Color(1, 0.95, 0.85, 0.35)}
const PROPS := "res://assets/vendor/quaternius_fantasy_props/Exports/glTF/"
const ORDER := ["claude-a", "claude-b", "codex"]
const DWELL := 1.1   # seconds a beat stays on screen before the same character shows the next one
const MAX_QUEUE := 6 # beyond this, oldest non-final beats are dropped (they stay in the Raw Log)

signal acted(e: Dictionary, did: String)
signal struck(id: String)          # an edit really landed (attack ok) -> monster flinches
signal tested(id: String, passed: bool)

var members := {}
var queues := {}     # id -> pending events, in real order
var busy_until := {}
var location: Node3D               # Hall or Field node: provides stations and the walk graph
var astar: AStar3D


func _ready() -> void:
	for id in ORDER:
		var spec: Dictionary = CAST[id]
		var c := make(spec)
		add_child(c)
		var w: Array = spec.weapon
		var held := c.hold_node(bow() if w[0] == "bow" else load(PROPS + w[0] + ".gltf").instantiate(), w[1], w[2])
		if w[0] == "bow": held.scale = Vector3.ONE * 0.8
		if spec.has("glow"):   # Yukari's tome glows like in the art
			var l := OmniLight3D.new()
			l.light_color = spec.glow
			l.light_energy = 0.6
			l.omni_range = 0.8
			held.add_child(l)
		members[id] = c


static func make(spec: Dictionary) -> GuildCharacter:
	return GuildCharacter.new(spec)


## Rinka's bow (no free pack has one): a tapered wooden arc with a string, built in code.
static func bow() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	var ring := 6
	var pts: Array[Vector3] = []
	for i in seg + 1:
		var t := float(i) / seg * 2.0 - 1.0          # -1..1 along the bow
		pts.append(Vector3(0, t * 0.62, -0.16 * (1.0 - t * t) + 0.08))
	for i in seg:
		var r0 := 0.022 * (1.0 - 0.55 * absf(float(i) / seg * 2.0 - 1.0))
		var r1 := 0.022 * (1.0 - 0.55 * absf(float(i + 1) / seg * 2.0 - 1.0))
		for j in ring:
			var a0 := TAU * j / ring
			var a1 := TAU * (j + 1) / ring
			var v := [pts[i] + Vector3(cos(a0) * r0, 0, sin(a0) * r0), pts[i] + Vector3(cos(a1) * r0, 0, sin(a1) * r0),
				pts[i + 1] + Vector3(cos(a1) * r1, 0, sin(a1) * r1), pts[i + 1] + Vector3(cos(a0) * r1, 0, sin(a0) * r1)]
			for idx in [0, 1, 2, 0, 2, 3]: st.add_vertex(v[idx])
	st.generate_normals()
	var limb := MeshInstance3D.new()
	limb.mesh = st.commit()
	limb.material_override = Toon.material(Color(0.42, 0.26, 0.14))
	root.add_child(limb)
	var string := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.003
	c.bottom_radius = 0.003
	c.height = 1.24
	string.mesh = c
	string.position = Vector3(0, 0, 0.08)
	string.material_override = Toon.material(Color(0.9, 0.88, 0.8), null, false)
	root.add_child(string)
	root.set_meta("toon", true)   # already toon-shaded
	return root


## Move party members (`ids`) into a location at their formation spots, instantly (done behind a fade).
func enter(loc: Node3D, ids: Array = ORDER) -> void:
	location = loc
	astar = loc.astar
	for id in ids:
		var st: Array = loc.station(id, "home")
		var c: GuildCharacter = members[id]
		c.path = []
		c.position = Vector3(st[0], 0, st[1])
		c.rotation.y = st[2]
		c.face_to = st[2]
		c.set_state(rest_state(), 0.1)
		queues[id] = []


func rest_state() -> String:
	return {"Field": "ready", "Hospital": "sit"}.get(location.name, "idle")


## Shortest path on the location's grid that also steps around the other party members.
func route(from: Vector3, to: Vector3, who := "") -> PackedVector3Array:
	var off: Array[int] = []
	for id in members:
		if id == who: continue
		var p: Vector3 = members[id].position
		for i in astar.get_point_ids():
			if astar.get_point_position(i).distance_to(p) < 0.7 and not astar.is_point_disabled(i):
				astar.set_point_disabled(i)
				off.append(i)
	var pts := astar.get_point_path(astar.get_closest_point(from), astar.get_closest_point(to))
	for i in off: astar.set_point_disabled(i, false)
	if pts.size() > 0: pts.remove_at(0)
	pts.append(to)
	return pts


func go(id: String, kind: String, then: String) -> void:
	var c: GuildCharacter = members[id]
	var station: Array = location.station(id, kind)
	var to := Vector3(station[0], 0, station[1])
	if c.position.distance_to(to) < 0.3:
		c.face_to = station[2]
		c.set_state(then)
	else:
		c.walk_to(route(c.position, to, id), then, station[2], queues.get(id, []).size() > 0)   # backlog -> jog


## Queue a real event for its character; beats play in order, each visible for at least DWELL seconds.
func push(e: Dictionary) -> void:
	var id: String = e.get("agent", "")
	if not members.has(id): return
	var q: Array = queues.get(id, [])
	q.append(e)
	while q.size() > MAX_QUEUE:
		var drop := q.find_custom(func(x): return x.type != "end")   # ponytail: drops oldest beats under bursts; Raw Log keeps all
		q.remove_at(drop if drop >= 0 else 0)
	queues[id] = q


func idle() -> bool:   # nobody walking and no beats pending
	for id in members:
		if members[id].state == "walk" or not queues.get(id, []).is_empty(): return false
	return true


const PERSONAL := 0.62   # characters never overlap: closer than this and they are pushed apart

func _process(dt: float) -> void:
	if location == null: return
	var ids := members.keys().filter(func(i): return members[i].visible)
	for a in ids.size():
		for b in range(a + 1, ids.size()):
			var ca: GuildCharacter = members[ids[a]]
			var cb: GuildCharacter = members[ids[b]]
			var d := cb.position - ca.position
			d.y = 0
			if d.length() < PERSONAL and d.length() < 6.0:
				var push := (d.normalized() if d.length() > 0.01 else Vector3.RIGHT) * (PERSONAL - d.length()) * minf(1.0, dt * 8.0)
				if ca.path.is_empty(): ca.position -= push * (1.0 if not cb.path.is_empty() else 0.5)
				if cb.path.is_empty(): cb.position += push * (1.0 if not ca.path.is_empty() else 0.5)
	var now := Clock.t
	for id in queues:
		var q: Array = queues[id]
		if q.is_empty() or now < busy_until.get(id, 0.0) or members[id].state == "walk": continue
		var e: Dictionary = q.pop_front()
		var did := on_event(e)
		busy_until[id] = now + (DWELL if did != "" else 0.0)
		acted.emit(e, did)


## Real event -> one state change. Returns a short description of what the scene did (for the Raw Log).
func on_event(e: Dictionary) -> String:
	var id: String = e.get("agent", "")
	var c: GuildCharacter = members[id]
	var st: String = e.get("status", "")
	var rest := rest_state()
	match e.get("type", ""):
		"start":
			go(id, "home", rest); return "takes position"
		"scout":
			if st == "start": go(id, "scout", "scout"); return "scouts"
		"attack":
			if st == "start": go(id, "melee", "attack"); return "strikes"
			if st == "ok": struck.emit(id); return "the edit lands"
			if st == "fail": c.set_state("hurt"); return "the edit fails"
		"channel":
			if st == "start": go(id, "home", "channel"); return "channels"
			if st == "ok": c.set_state("cast"); return "the command succeeds"
			if st == "fail": c.set_state("hurt"); return "the command fails"
			c.set_state(rest); return "result unknown"
		"test":
			if st == "pass": go(id, "home", "cast"); tested.emit(id, true); return "tests pass"
			if st == "fail": go(id, "home", "hurt"); tested.emit(id, false); return "tests fail"
		"thinking":
			if c.state != "walk": c.set_state("think"); return "thinks"
		"chat":
			c.set_state("talk"); return "speaks"
		"end":   # one agent's turn ended; the QUEST outcome is decided by the Director, not here
			if st == "failure": c.set_state("hurt"); return "turn ended with an error"
			go(id, "home", rest); return "turn finished"
	return ""
