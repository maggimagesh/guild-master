class_name Hospital extends Node3D
## The infirmary a failed party is brought to. Beds, potion shelves, a healer (ambient NPC: she stands for no
## signal), and the Guild Master's advice desk. The failure report and the instruction box are 2D UI (director.gd).

const PROPS := "res://assets/vendor/quaternius_fantasy_props/Exports/glTF/"
const W := 10.0
const D := 8.0
const H := 4.6
const BEDS := {"claude-a": Vector3(-2.6, 0, -2.4), "claude-b": Vector3(0.0, 0, -2.4), "codex": Vector3(2.6, 0, -2.4)}
const DESK := Vector3(-3.0, 0, 1.6)

var astar := AStar3D.new()
var patients: Array = []   # quest party, filling beds left to right (the report panel covers the right side)
var healer: GuildCharacter


func _init() -> void:
	name = "Hospital"
	var floor_m := Toon.material(Color(1, 1, 1), Hall.planks(), false, Color(0, 0, 0, 0))
	Hall.box(self, Vector3(0, -0.05, -0.5), Vector3(W, 0.1, D), floor_m, 2.0)
	var plaster := Toon.material(Color(1.0, 0.98, 0.96), Hall.plaster_tex(), false, Color(0, 0, 0, 0))
	var trim := Toon.material(Color(0.42, 0.28, 0.18))
	Hall.box(self, Vector3(-W / 2, H / 2, -0.5), Vector3(0.3, H, D), plaster)
	Hall.box(self, Vector3(W / 2, H / 2, -0.5), Vector3(0.3, H, D), plaster)
	for p in [[-4.1, 1.8], [0.0, 2.2], [4.1, 1.8]]:   # back wall piers between two windows
		Hall.box(self, Vector3(p[0], H / 2, -4.5), Vector3(p[1], H, 0.3), plaster)
	Hall.box(self, Vector3(0, 0.75, -4.5), Vector3(W, 1.5, 0.3), plaster)
	Hall.box(self, Vector3(0, H - 0.4, -4.5), Vector3(W, 0.8, 0.3), plaster)
	for x in [-2.1, 2.1]:
		Hall.window(self, Vector3(x, 2.6, -4.5))
	Hall.box(self, Vector3(0, 0.12, -4.3), Vector3(W, 0.24, 0.06), trim)       # skirting
	Hall.box(self, Vector3(0, H + 0.05, -0.5), Vector3(W, 0.1, D), Toon.material(Color(0.86, 0.8, 0.72), null, false, Color(0, 0, 0, 0)))
	for z in [-3.0, 0.0, 2.5]:
		Hall.box(self, Vector3(0, H - 0.2, z), Vector3(W, 0.26, 0.26), trim)
	for id in BEDS:
		prop("Bed_Twin1", BEDS[id], 0.0)
		prop("Nightstand_Shelf", BEDS[id] + Vector3(1.15, 0, -0.6), 0.0)
		prop("Potion_1", BEDS[id] + Vector3(1.15, 0.62, -0.6))
	prop("Shelf_Small_Bottles", Vector3(-4.75, 0, -1.0), PI / 2)
	prop("Shelf_Small_Bottles", Vector3(4.75, 0, -1.0), -PI / 2)
	prop("Cauldron", Vector3(3.8, 0, 1.4))
	prop("Bookcase_2", Vector3(-4.7, 0, 1.6), PI / 2)
	prop("Vase_2", Vector3(4.4, 0, -3.8))
	for id in BEDS: prop("Book_Simplified_Single", BEDS[id] + Vector3(1.05, 0.62, -0.45), 0.6)
	prop("Table_Large", DESK, PI / 2)           # the Guild Master's advice desk
	prop("Chair_1", DESK + Vector3(0.9, 0, 0), -PI / 2)
	prop("Book_Stack_1", DESK + Vector3(0, 0.82, -0.4))
	prop("Scroll_2", DESK + Vector3(0.1, 0.82, 0.2))
	prop("CandleStick", DESK + Vector3(-0.2, 0.82, 0.6))
	var lamp := OmniLight3D.new()   # warm, calm light over the desk
	lamp.light_color = Grade.TORCH
	lamp.light_energy = 0.9
	lamp.omni_range = 5.0
	lamp.position = DESK + Vector3(0, 1.6, 0)
	add_child(lamp)


func add_healer() -> void:   # called once the node is in the tree (characters need the animation library)
	var spec := {"id": "healer", "model": "HairSample_Female",   # white-dressed healer
		"looks": {"_HAIR": {"replace": 1.0, "tint": Color(1.0, 0.86, 0.58)}}, "rim": Color(1, 0.95, 0.85, 0.4)}
	healer = GuildCharacter.new(spec)
	healer.position = position + Vector3(1.3, 0, -1.4)
	healer.rotation.y = -PI / 2
	get_parent().add_child(healer)
	healer.set_state("channeling", 0.0)   # tending the beds


func prop(file: String, pos: Vector3, rot := 0.0) -> Node3D:
	var n: Node3D = load(PROPS + file + ".gltf").instantiate()
	Toon.apply(n)
	n.position = pos
	n.rotation.y = rot
	add_child(n)
	return n


## Station kinds: "home" = sitting on the edge of its bed, facing the room.
func station(id: String, kind: String) -> Array:
	var order := [BEDS["claude-a"], BEDS["claude-b"], BEDS["codex"]]
	var b: Vector3 = order[maxi(0, patients.find(id))]
	var p := b + Vector3(0, 0, 1.0) + position
	return [p.x, p.z, 0.0]


func build_graph() -> void:   # after the node is positioned (points are global)
	var ids := {}
	var n := 0
	for xi in range(-8, 9):
		for zi in range(-6, 6):
			var lp := Vector3(xi * 0.5, 0, zi * 0.5)
			astar.add_point(n, lp + position)
			ids[Vector2i(xi, zi)] = n
			n += 1
	for k: Vector2i in ids:
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if ids.has(k + d): astar.connect_points(ids[k], ids[k + d])
