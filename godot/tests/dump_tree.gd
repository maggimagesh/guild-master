extends SceneTree
## Dev helper: print a scene's node tree and its skeleton's bones.  godot --headless --path godot -s tests/dump_tree.gd -- res://x.glb
func _init() -> void:
	var p: String = OS.get_cmdline_user_args()[0]
	var n: Node = load(p).instantiate()
	_walk(n, 0)
	for s: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
		var names := []
		for i in s.get_bone_count(): names.append(s.get_bone_name(i))
		print("BONES ", s.name, " ", names.size(), ": ", ", ".join(names))
	quit()
func _walk(n: Node, d: int) -> void:
	if d < 4: print("  ".repeat(d), n.name, " <", n.get_class(), ">")
	for c in n.get_children(): _walk(c, d + 1)
