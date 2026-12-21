extends Node3D
## Dev tool: bone-space axes (X red, Y green, Z blue, 0.3 m) on Head / UpperChest / Hips, front and side views.
func _ready() -> void:
	Grade.environment(self)
	for side in 2:
		var c := Party.make(Party.CAST["claude-a"])
		c.position = Vector3(side * 1.6 - 0.8, 0, 0)
		c.rotation.y = 0.0 if side == 0 else PI / 2
		add_child(c)
		c.set_state("idle", 0.0)
		for bone in ["Head", "UpperChest", "Hips"]:
			var ba := BoneAttachment3D.new()
			ba.bone_name = bone
			c.skeleton.add_child(ba)
			for ax in 3:
				var m := MeshInstance3D.new()
				var b := BoxMesh.new()
				b.size = Vector3(0.3 if ax == 0 else 0.015, 0.3 if ax == 1 else 0.015, 0.3 if ax == 2 else 0.015)
				m.mesh = b
				m.position = Vector3(0.15 if ax == 0 else 0, 0.15 if ax == 1 else 0, 0.15 if ax == 2 else 0)
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.no_depth_test = true
				mat.albedo_color = [Color.RED, Color.GREEN, Color.BLUE][ax]
				m.material_override = mat
				ba.add_child(m)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.2, 3.6), Vector3(0, 1.0, 0))
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://") + "../docs/screens/_axes.png")
	get_tree().quit()
