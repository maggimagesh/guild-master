class_name Field extends Node3D
## The battlefield: a sunny meadow clearing. Stations are around the monster; the walk grid is local to the field.
## Trees, rocks and flowers come from the CC0 Stylized Nature MegaKit when it is present.

const MONSTER := Vector3(0, 0, -3.5)       # local
const NATURE := "res://assets/vendor/quaternius_stylized_nature/"
const HOME := {"claude-a": [-1.7, 0.6], "claude-b": [0.0, 1.3], "codex": [1.7, 0.6]}
const SCOUT := {"claude-a": [-3.6, -2.2], "claude-b": [-3.0, 0.2], "codex": [3.6, -2.2]}
const MELEE := {"claude-a": [-1.1, -2.2], "claude-b": [0.0, -1.9], "codex": [1.1, -2.2]}

var astar := AStar3D.new()
var temp: Array[Node] = []


func _init() -> void:
	name = "Field"
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	var m := Toon.material(Color(1, 1, 1), grass(), false, Color(0, 0, 0, 0))
	m.set_shader_parameter("uv_scale", Vector2(90, 90))
	g.material_override = m
	add_child(g)
	_nature()


func build_graph() -> void:
	var ids := {}
	var n := 0
	for xi in range(-12, 13):
		for zi in range(-12, 8):
			var lp := Vector3(xi * 0.5, 0, zi * 0.5)
			if lp.distance_to(MONSTER) < 1.4: continue
			astar.add_point(n, lp + position)
			ids[Vector2i(xi, zi)] = n
			n += 1
	for k: Vector2i in ids:
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if ids.has(k + d): astar.connect_points(ids[k], ids[k + d])


## [global x, global z, facing toward the monster]
func station(id: String, kind: String) -> Array:
	var src: Dictionary = {"scout": SCOUT, "melee": MELEE}.get(kind, HOME)
	var p := Vector3(src[id][0], 0, src[id][1])
	var to := MONSTER - p
	var gp := p + position
	return [gp.x, gp.z, atan2(to.x, to.z)]


func _nature() -> void:
	var dir := NATURE + "glTF/"
	if not DirAccess.dir_exists_absolute(dir): return
	_grass(dir)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var files := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".gltf"))
	var pick := func(prefixes: Array) -> Array: return files.filter(func(f): return prefixes.any(func(p): return f.begins_with(p)))
	var trees: Array = pick.call(["CommonTree", "Pine", "Birch", "Tree"])
	var small: Array = pick.call(["Bush", "Rock_Medium", "Flower", "Grass", "Plant_1.", "Plant_7.", "Fern", "Mushroom", "Clover"])
	for i in 26:   # a ring of trees around the clearing
		if trees.is_empty(): break
		var a := i * TAU / 26.0 + rng.randf_range(-0.08, 0.08)
		var r := rng.randf_range(10.0, 17.0)
		_place(dir + trees[rng.randi() % trees.size()], Vector3(cos(a) * r, 0, sin(a) * r - 3.0), rng.randf() * TAU, rng.randf_range(0.9, 1.4))
	for i in 70:
		if small.is_empty(): break
		var a := rng.randf() * TAU
		var r := rng.randf_range(4.5, 12.0)
		var lp := Vector3(cos(a) * r, 0, sin(a) * r - 3.0)
		if lp.z > -1.5 and absf(lp.x) < 8.0: continue   # keep the camera's foreground and the party's lane clear
		_place(dir + small[rng.randi() % small.size()], Vector3(cos(a) * r, 0, sin(a) * r - 3.0), rng.randf() * TAU, rng.randf_range(0.8, 1.3))
	_flush()


## Nature props are GPU-instanced: one MultiMesh per (model, surface set), so 130+ trees and plants cost a few draw
## calls. No outline pass, no cast shadows (perf); leaves sway in the wind (shaders/foliage.gdshader).
var _batches := {}   # path -> Array[Transform3D]

func _place(path: String, p: Vector3, rot: float, s: float) -> void:
	p.y = height(p.x, p.z) - 0.05
	if not _batches.has(path): _batches[path] = []
	_batches[path].append(Transform3D(Basis(Vector3.UP, rot).scaled(Vector3.ONE * s), p))


func _flush() -> void:
	for path in _batches:
		var n: Node3D = load(path).instantiate()
		Toon.apply(n, {}, [""])
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var mesh := mi.mesh.duplicate() as Mesh
			for k in mesh.get_surface_count():
				var m := mi.get_active_material(k)
				if m is BaseMaterial3D and (m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA):
					m = _foliage(m)
				if m: mesh.surface_set_material(k, m)
			var local := (n as Node3D).global_transform.affine_inverse() * mi.global_transform if n.is_inside_tree() else _rel(n, mi)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			var xs: Array = _batches[path]
			mm.instance_count = xs.size()
			for i in xs.size(): mm.set_instance_transform(i, xs[i] * local)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
		n.free()
	_batches.clear()


static func _rel(root: Node3D, n: Node3D) -> Transform3D:   # n's transform relative to root (outside the tree)
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != root and c is Node3D:
		t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


## Victory loot: a chest and a parchment with the real summary.
func show_loot(summary: String) -> void:
	var chest: Node3D = load(Hall.PROPS + "Chest_Wood.gltf").instantiate()
	Toon.apply(chest)
	chest.position = MONSTER + Vector3(0, 0, 0.3)
	add_child(chest)
	temp.append(chest)
	temp.append(_scroll("QUEST COMPLETE", summary, Color(0.2, 0.45, 0.15)))


## Failure: what went wrong, in the agents' own words (the hospital comes in milestone 5).
func show_report(summary: String) -> void:
	temp.append(_scroll("QUEST FAILED", summary, Color(0.6, 0.12, 0.1)))


func _scroll(head: String, body: String, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = "\n" + body.substr(0, 420)
	l.font_size = 30
	l.pixel_size = 0.0045
	l.width = 900
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(0.22, 0.13, 0.08)
	l.outline_size = 0
	var h := Label3D.new()   # coloured header
	h.text = head
	h.font_size = 44
	h.pixel_size = 0.0045
	h.modulate = col
	h.outline_size = 8
	h.outline_modulate = Color(1, 0.97, 0.88)
	h.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	h.no_depth_test = true
	h.render_priority = 3
	h.position = Vector3(0, 0.75, 0.01)
	l.add_child(h)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = MONSTER + Vector3(0, 2.6, 0)
	var bg := MeshInstance3D.new()   # parchment card behind the text
	var q := QuadMesh.new()
	q.size = Vector2(4.6, 2.6)
	bg.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.97, 0.92, 0.78, 0.95)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	bg.material_override = m
	bg.position = Vector3(0, 0, -0.01)
	l.add_child(bg)
	l.render_priority = 2
	add_child(l)
	return l


func clear() -> void:
	for n in temp: n.queue_free()
	temp.clear()


static func grass() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for y in 128:
		for x in 128:
			var n := sin(x * 0.21 + sin(y * 0.13) * 2.0) * 0.5 + sin(y * 0.17 + x * 0.05) * 0.5
			var c := Color(0.47, 0.7, 0.33).lerp(Color(0.34, 0.56, 0.27), 0.5 + n * 0.3 + rng.randf() * 0.15)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
