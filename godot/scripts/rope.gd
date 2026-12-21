class_name Rope extends Node3D
## Braids and ponytails: a verlet rope. The first point is pinned to the head bone; the others have inertia and
## gravity, keep their segment lengths, are pulled gently back toward the designed shape (stiffer near the root),
## and are pushed out of the torso so they never pass through the body.

var anchor: Node3D               # BoneAttachment3D on the head
var body: Node3D                 # the character (torso collision)
var rest: Array[Vector3] = []    # points in anchor space (the designed shape)
var pts: Array[Vector3] = []     # world positions
var prev: Array[Vector3] = []
var seg: Array[float] = []
var beads: Array[Node3D] = []
const GRAVITY := Vector3(0, -9.8, 0)
const TORSO_R := 0.16


func setup(a: Node3D, b: Node3D, rest_pts: Array[Vector3], spheres: Array[Node3D]) -> void:
	anchor = a
	body = b
	rest = rest_pts
	beads = spheres
	top_level = true
	for i in rest.size():
		if i > 0: seg.append(rest[i].distance_to(rest[i - 1]))


func _init_points() -> void:   # once the character is in the scene (global transforms are valid)
	for i in rest.size():
		var w := anchor.global_transform * rest[i]
		pts.append(w)
		prev.append(w)


func _physics_process(dt: float) -> void:
	if anchor == null or not is_instance_valid(anchor) or not anchor.is_inside_tree(): return
	if pts.is_empty(): _init_points()
	var n := pts.size()
	if pts[0].distance_to(anchor.global_transform * rest[0]) > 3.0:   # teleported (location change): reset
		for i in n:
			pts[i] = anchor.global_transform * rest[i]
			prev[i] = pts[i]
	for i in range(1, n):                            # verlet: inertia + gravity, light air damping
		var cur := pts[i]
		pts[i] += (pts[i] - prev[i]) * 0.96 + GRAVITY * dt * dt
		prev[i] = cur
	pts[0] = anchor.global_transform * rest[0]
	for i in range(1, n):                            # shape memory: stiff at the root, loose at the tip
		var k := lerpf(0.6, 0.22, float(i) / (n - 1))   # the designed shape holds; motion adds bounce on top
		pts[i] = pts[i].lerp(anchor.global_transform * rest[i], 1.0 - pow(1.0 - k, dt * 60.0))
	for _it in 3:                                    # keep segment lengths
		for i in range(1, n):
			var d := pts[i] - pts[i - 1]
			var l := d.length()
			if l > 0.0001:
				var fix := d * (1.0 - seg[i - 1] / l)
				if i == 1: pts[i] -= fix
				else:
					pts[i] -= fix * 0.5
					pts[i - 1] += fix * 0.5
	var c := body.global_position                    # torso: a vertical capsule around the spine
	for i in range(1, n):
		var p := pts[i]
		if p.y > c.y + 0.85 and p.y < c.y + 1.5:
			var h := Vector2(p.x - c.x, p.z - c.z)
			if h.length() < TORSO_R:
				h = h.normalized() * TORSO_R if h.length() > 0.001 else Vector2(0, TORSO_R)
				pts[i] = Vector3(c.x + h.x, p.y, c.z + h.y)


func _process(_dt: float) -> void:
	# beads follow the rope (spheres are placed between simulated points)
	var n := pts.size()
	if n < 2: return
	for b in beads.size():
		var t: float = float(b) / maxi(1, beads.size() - 1) * (n - 1)
		var i := mini(int(t), n - 2)
		beads[b].global_position = pts[i].lerp(pts[i + 1], t - i)
