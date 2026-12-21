class_name Toon
## Converts imported PBR materials to the vendored cel shader (3-step ramp, rim light) plus an inverted-hull outline.

const CEL := preload("res://addons/cel_shader/cel-shader-base.gdshader")
const OUTLINE := preload("res://addons/cel_shader/outline.gdshader")
static var _white: ImageTexture


static func white() -> ImageTexture:
	if _white == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white


## A toon material. `rim` is the fresnel colour (alpha = width); `spec` alpha = glossiness.
static func material(color: Color, tex: Texture2D = null, outline := true, rim := Color(1, 0.9, 0.8, 0.35), spec := Color(0.15, 0.15, 0.15, 0.4)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CEL
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("base_texture", tex if tex else white())
	m.set_shader_parameter("specular", spec)
	m.set_shader_parameter("fresnel", rim)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		m.next_pass = o
	return m


## Replace every surface material under `root`. `tints` maps a material-name substring to a colour multiplier.
## `flats` maps a substring to a flat colour that replaces the texture (anime-style flat hair).
static func apply(root: Node, tints := {}, no_outline := ["Eye"], rim := Color(1, 0.9, 0.8, 0.35), flats := {}) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			var name := String(src.resource_name) if src else ""
			if src is BaseMaterial3D and (src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or src.alpha_scissor_threshold < 1.0 and src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR):
				# cut-out foliage keeps its alpha: Godot's built-in toon ramp, double-sided, no outline
				var leaf := src.duplicate() as BaseMaterial3D
				leaf.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				leaf.specular_mode = BaseMaterial3D.SPECULAR_TOON
				leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(i, leaf)
				continue
			var color := Color.WHITE
			var tex: Texture2D = null
			if src is BaseMaterial3D:
				color = src.albedo_color
				tex = src.albedo_texture
			for key in tints:
				if key in name or key in String(mi.name):
					color *= tints[key]
			for key in flats:
				if key in String(mi.name) or key in name:   # material match also colours the brows like the hair
					color = flats[key]
					tex = null
			var outline := not no_outline.any(func(k): return k in name or k in String(mi.name))
			mi.set_surface_override_material(i, material(color, tex, outline, rim))


const ANIME := preload("res://shaders/anime.gdshader")
const ANIME_BLEND := preload("res://shaders/anime_blend.gdshader")
const ANIME_LINE := preload("res://shaders/anime_outline.gdshader")

## VRoid model -> anime shading. `shade`: material name -> MToon shade multiplier (from the VRM, tools/prep_vrm.py).
## `looks`: material-name substring -> recolour {tint, hue, sat, val, replace, shade, emission} (later keys win).
## Face decals blend; eyes and face parts get no outline; hair, skin and clothes get colour-matched line art.
static func anime(root: Node, shade: Dictionary, looks := {}, rim := Color(1, 0.97, 0.92, 0.35)) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null: continue
			var n := String(src.resource_name)
			var blend := src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and not "_HAIR" in n
			var m := ShaderMaterial.new()
			m.shader = ANIME_BLEND if blend else ANIME
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			var is_face := "_FACE" in n or "_EYE" in n or "Face_00_SKIN" in n
			var sh: Array = shade.get(n, [0.8, 0.75, 0.88])
			var p := {"tint": src.albedo_color, "shade": Vector3(sh[0], sh[1], sh[2]), "face": 1.0 if is_face else 0.0,
				"rim_color": Color(0, 0, 0, 0) if "_EYE" in n or "_FACE" in n else rim}
			if src.emission_enabled and src.emission_texture:
				p.emission_tex = src.emission_texture
				p.emission_energy = 0.0   # VRoid emission maps are subtle design glows: opt in per look ("emission")
			for key in looks:
				if key in n:
					for k in looks[key]:
						p[{"hue": "hue_shift", "sat": "sat_mul", "val": "val_mul", "emission": "emission_energy"}.get(k, k)] = looks[key][k]
			if p.shade is Color: p.shade = Vector3(p.shade.r, p.shade.g, p.shade.b)
			for k in p: m.set_shader_parameter(k, p[k])
			if blend: m.render_priority = 1
			elif not ("_EYE" in n or "_FACE" in n):
				var o := ShaderMaterial.new()
				o.shader = ANIME_LINE
				for k in p: o.set_shader_parameter(k, p[k])
				o.set_shader_parameter("albedo_tex", src.albedo_texture)
				o.set_shader_parameter("width", 1.5 if "_HAIR" in n else 1.15)
				m.next_pass = o
			mi.set_surface_override_material(i, m)
