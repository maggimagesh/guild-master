class_name Hall extends Node3D
## The Guild Hall: stone walls, plank floor, tall daylight windows, golden torches, the quest board, the round table,
## a training dummy (melee beats while in the hall), bookcases and a chandelier from the CC0 Fantasy Props MegaKit.

const W := 14.0   # x: -7..7
const D := 12.0   # z: -8..4
const H := 6.0
const PROPS := "res://assets/vendor/quaternius_fantasy_props/Exports/glTF/"
const DOOR := Vector3(6.2, 0, 2.6)          # where the party leaves for the field
const TABLE_C := Vector3(3.6, 0, -3.2)
const DUMMY := Vector3(-2.6, 0, -3.2)
## Stations: [x, z, facing]. Facing 0 = toward the camera (+z), PI = toward the back wall.
const HOME := {"claude-a": [-1.6, -0.6, 0.15], "claude-b": [0.0, -1.1, 0.0], "codex": [1.6, -0.6, -0.15]}
const BOARD := {"claude-a": [-4.9, -5.7, PI], "claude-b": [-4.2, -5.7, PI], "codex": [-3.5, -5.7, PI]}

var astar := AStar3D.new()
var notes: Array[Label3D] = []


func _init() -> void:
	name = "Hall"
	var floor_tex := planks()
	var stone_tex := stones()
	var root := self
	box(root, Vector3(0, -0.05, -2), Vector3(W, 0.1, D), Toon.material(Color(1, 1, 1), floor_tex, false, Color(0, 0, 0, 0)), 2.0)
	var stone := Toon.material(Color(1, 1, 1), stone_tex, false, Color(0, 0, 0, 0))
	box(root, Vector3(-W / 2, H / 2, -2), Vector3(0.4, H, D), stone, 3.2)
	box(root, Vector3(W / 2, H / 2, -2), Vector3(0.4, H, D), stone, 3.2)
	var bz := -8.0
	for p in [[-6.275, 1.45], [-2.125, 1.65], [2.125, 1.65], [6.275, 1.45]]:   # piers between the 2.6 m windows
		box(root, Vector3(p[0], H / 2, bz), Vector3(p[1], H, 0.5), stone, 3.2)
	box(root, Vector3(0, 0.6, bz), Vector3(W, 1.2, 0.5), stone, 3.2)          # sill wall
	box(root, Vector3(0, H - 0.6, bz), Vector3(W, 1.2, 0.5), stone, 3.2)      # lintel
	for x in [-4.25, 0.0, 4.25]:
		window(root, Vector3(x, 3.0, bz))
	var wood := Toon.material(Color(0.42, 0.26, 0.16), null, true, Color(1, 0.8, 0.6, 0.2))
	for z in [-6.0, -3.0, 0.0, 3.0]:
		box(root, Vector3(0, H - 0.25, z), Vector3(W, 0.35, 0.35), wood)
	for x in [-6.4, 6.4]:
		for z in [-6.0, -3.0, 0.0]:
			box(root, Vector3(x, H / 2, z), Vector3(0.35, H, 0.35), wood)
	box(root, Vector3(0, H + 0.05, -2), Vector3(W, 0.1, D), Toon.material(Color(0.2, 0.13, 0.09), null, false, Color(0, 0, 0, 0)))
	torch(root, Vector3(-6.75, 2.6, -1.5), 1)
	torch(root, Vector3(6.75, 2.6, -1.5), -1)
	torch(root, Vector3(-6.75, 2.6, -5.0), 1)
	torch(root, Vector3(6.75, 2.6, -5.0), -1)
	board(root, Vector3(-4.2, 0, -6.9))
	table(root, TABLE_C)
	# CC0 props
	prop("Chandelier", Vector3(0, H - 1.15, -2.5))
	prop("Bookcase_2", Vector3(-6.55, 0, -3.2), PI / 2)
	prop("Bookcase_2", Vector3(-6.55, 0, 0.6), PI / 2)
	prop("Dummy", DUMMY, 0.3)
	prop("WeaponStand", Vector3(6.5, 0, -5.8), -PI / 2)
	prop("Banner_1", Vector3(-2.125, 3.6, -7.7))
	prop("Banner_2", Vector3(2.125, 3.6, -7.7))
	prop("Barrel", Vector3(6.3, 0, -1.0))
	prop("Chest_Wood", Vector3(-6.2, 0, -6.6), PI / 2)
	for i in 3:
		var a := -PI * 0.75 + i * PI * 0.5
		prop("Chair_1", TABLE_C + Vector3(cos(a), 0, sin(a)) * 1.55, atan2(-cos(a), -sin(a)))
	prop("CandleStick_Triple", TABLE_C + Vector3(0, 0.83, 0))
	prop("Mug", TABLE_C + Vector3(0.5, 0.83, 0.3))
	door()
	_build_graph()


func prop(file: String, pos: Vector3, rot := 0.0) -> Node3D:
	var n: Node3D = load(PROPS + file + ".gltf").instantiate()
	Toon.apply(n)
	n.position = pos
	n.rotation.y = rot
	add_child(n)
	return n


func door() -> void:
	var frame := Toon.material(Color(0.3, 0.19, 0.12))
	box(self, Vector3(W / 2 - 0.25, 1.4, 2.6), Vector3(0.3, 2.8, 0.25), frame)    # opening framed in the right wall
	var leaf := box(self, Vector3(W / 2 - 0.15, 1.3, 2.6 + 0.0), Vector3(0.08, 2.5, 1.5), Toon.material(Color(0.45, 0.29, 0.17)))
	leaf.name = "DoorLeaf"


func station(id: String, kind: String) -> Array:
	match kind:
		"scout": return BOARD[id]
		"melee":
			var o := ORDER_X.get(id, 0.0) as float
			return [DUMMY.x + o, DUMMY.z + 1.1, PI]
		"door": return [DOOR.x - 0.6, DOOR.z, PI / 2]
	return HOME[id]
const ORDER_X := {"claude-a": -0.7, "claude-b": 0.0, "codex": 0.7}


## Real quests on the board: one note per quest (newest first), title + real state.
func set_quests(quests: Array) -> void:
	for i in notes.size():
		if i < quests.size():
			var q: Dictionary = quests[i]
			notes[i].text = "%s\n— %s —" % [String(q.get("title", "")).substr(0, 34), String(q.get("state", "")).replace("_", " ").to_upper()]
		else:
			notes[i].text = ""


## Walk grid (0.5 m) avoiding the table, the board, the dummy and the walls.
func _build_graph() -> void:
	var ids := {}
	var n := 0
	for xi in range(-12, 13):
		for zi in range(-14, 7):
			var p := Vector3(xi * 0.5, 0, zi * 0.5)
			if p.distance_to(TABLE_C) < 1.9 or p.distance_to(DUMMY) < 0.6: continue
			if p.z < -6.3 and p.x > -5.8 and p.x < -2.6: continue
			astar.add_point(n, p)
			ids[Vector2i(xi, zi)] = n
			n += 1
	for k: Vector2i in ids:
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if ids.has(k + d):
				astar.connect_points(ids[k], ids[k + d])


## `tile` > 0: repeat the material's texture every `tile` metres (BoxMesh packs its 6 faces into a 3×2 UV atlas).
static func box(root: Node3D, pos: Vector3, size: Vector3, mat: Material, tile := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos
	if mat is ShaderMaterial and tile > 0:
		mat = mat.duplicate()
		var v := size.z if size.y < 0.5 else size.y   # floors/ceilings tile across depth, walls up their height
		mat.set_shader_parameter("uv_scale", Vector2(maxf(size.x, size.z) * 3.0 / tile, v * 2.0 / tile))
	mi.material_override = mat
	root.add_child(mi)
	return mi


static func window(root: Node3D, pos: Vector3) -> void:
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 3.6)
	glass.mesh = q
	glass.material_override = Grade.sky_material()
	glass.position = pos + Vector3(0, 0, -0.1)
	root.add_child(glass)
	var frame := Toon.material(Color(0.18, 0.12, 0.09))
	box(root, pos, Vector3(0.12, 3.6, 0.12), frame)
	box(root, pos + Vector3(0, 0.6, 0), Vector3(2.6, 0.12, 0.12), frame)


static func torch(root: Node3D, pos: Vector3, facing: int) -> void:
	box(root, pos + Vector3(0.15 * facing, -0.25, 0), Vector3(0.12, 0.55, 0.12), Toon.material(Color(0.25, 0.16, 0.1)))
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.albedo_color = Color(1, 0.62, 0.25)
	flame.emission_enabled = true
	flame.emission = Color(1, 0.55, 0.2)
	flame.emission_energy_multiplier = 4.0
	var f := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.11
	s.height = 0.3
	f.mesh = s
	f.material_override = flame
	f.position = pos + Vector3(0.15 * facing, 0.12, 0)
	root.add_child(f)
	var l := OmniLight3D.new()
	l.light_color = Grade.TORCH
	l.light_energy = 1.1
	l.omni_range = 6.0
	l.shadow_enabled = true
	l.position = pos + Vector3(0.45 * facing, 0.2, 0)
	l.add_to_group("torches")
	root.add_child(l)


func board(root: Node3D, pos: Vector3) -> void:
	var wood := Toon.material(Color(0.36, 0.22, 0.13))
	box(root, pos + Vector3(0, 1.6, 0), Vector3(2.6, 1.7, 0.12), wood)
	for x in [-1.2, 1.2]:
		box(root, pos + Vector3(x, 1.2, 0.05), Vector3(0.15, 2.4, 0.15), wood)
	var paper := Toon.material(Color(0.94, 0.88, 0.72), null, true, Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 6:
		var p := box(root, pos + Vector3(-0.85 + (i % 3) * 0.85, 2.0 - (i / 3) * 0.75, 0.08), Vector3(0.7, 0.6, 0.01), paper)
		p.rotation.z = rng.randf_range(-0.06, 0.06)
		var l := Label3D.new()
		l.font_size = 36
		l.pixel_size = 0.0014
		l.modulate = Color(0.25, 0.14, 0.08)
		l.outline_size = 0
		l.width = 460
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.position = Vector3(0, 0, 0.012)
		l.text = ""
		p.add_child(l)
		notes.append(l)


static func table(root: Node3D, pos: Vector3) -> void:
	var wood := Toon.material(Color(0.45, 0.28, 0.16))
	var top := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 1.3
	c.bottom_radius = 1.3
	c.height = 0.1
	top.mesh = c
	top.material_override = wood
	top.position = pos + Vector3(0, 0.78, 0)
	root.add_child(top)
	box(root, pos + Vector3(0, 0.38, 0), Vector3(0.25, 0.76, 0.25), wood)


## Warm plaster with soft painted mottling (not a flat colour).
static func plaster_tex() -> NoiseTexture2D:
	var base := Color(0.93, 0.87, 0.78)
	var t := NoiseTexture2D.new()
	t.seamless = true
	t.width = 256
	t.height = 256
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 3
	t.noise = n
	var g := Gradient.new()
	g.colors = PackedColorArray([base * Color(0.9, 0.86, 0.82), base, base * Color(1.03, 1.02, 1.0)])
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	t.color_ramp = g
	return t


static func planks() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for row in 8:
		var base := Color(0.68, 0.53, 0.32).lerp(Color(0.58, 0.44, 0.26), rng.randf())
		var seam := rng.randi_range(0, 255)
		for y in range(row * 32, row * 32 + 32):
			for x in 256:
				var c := base.darkened(0.06 * sin(x * 0.11 + row * 3.0 + sin(x * 0.02) * 4.0))
				if y % 32 < 2 or (x == seam or x == (seam + 1) % 256): c = base.darkened(0.3)
				img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func stones() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for row in 8:
		var off := 0 if row % 2 == 0 else 32
		var x0 := -off
		while x0 < 256:
			var w := rng.randi_range(48, 80)
			var base := Color(0.7, 0.66, 0.6).lerp(Color(0.6, 0.56, 0.52), rng.randf())
			for y in range(row * 32, row * 32 + 32):
				for x in range(maxi(x0, 0), mini(x0 + w, 256)):
					var mortar := y % 32 < 3 or x - x0 < 3
					img.set_pixel(x, y, Color(0.45, 0.42, 0.42) if mortar else base)
			x0 += w
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
