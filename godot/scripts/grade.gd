class_name Grade
## The look, in one place. Target: a vivid open-world anime style (Genshin-like): deep saturated sky, rich greens
## and reds, crisp cel shadows that stay coloured but dark enough to read, clean highlights, bloom only on real light
## sources, and almost no haze near the camera. Everything here is tone/lighting, not assets.

const AMBIENT := Color(0.42, 0.56, 0.95)     # outdoors: sky-blue fill, shadows read cool and saturated, never grey
const AMBIENT_INDOOR := Color(0.72, 0.58, 0.52)   # indoors: warm bounce from wood and plaster
const DAYLIGHT := Color(1.0, 0.97, 0.9)
const TORCH := Color(1.0, 0.72, 0.38)        # warm, golden torch / fire light


static func environment(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ShaderMaterial.new()                 # painted anime sky with drifting cumulus (shaders/sky.gdshader)
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL     # clouds move; the (tiny) radiance map refreshes over a few frames
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC   # punchy and saturated (AgX desaturated everything)
	env.tonemap_exposure = 1.05
	env.tonemap_white = 5.0
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0                           # no global bloom wash: only bright things glow
	env.glow_hdr_threshold = 2.4                   # white clothes and faces never bloom; the sun, fire, magic do
	env.set_glow_level(1, 0.6)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 0.5)
	env.ssao_enabled = true
	env.ssao_intensity = 1.6                       # crisp contact shadows ground the characters
	env.ssao_radius = 0.8
	env.ssao_light_affect = 0.0
	env.fog_enabled = true                         # haze only far away, never over the action
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.66, 0.84, 1.0)   # aerial perspective: distant hills and mountains turn sky-blue
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 300.0
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0025            # just enough for the hall's sunbeams
	env.volumetric_fog_length = 24.0
	env.volumetric_fog_albedo = Color(1.0, 0.97, 0.9)
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.84)     # warm white: clean, not orange
	sun.light_energy = 2.1
	sun.light_volumetric_fog_energy = 2.0
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.9
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 32.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.5                         # soft-edged, not pixel stair-steps (with the soft filter, settings.gd)
	sun.rotation_degrees = Vector3(-38, -78, 0)   # afternoon sun from the left, through the hall's arched windows
	root.add_child(sun)
	var hearth := OmniLight3D.new()       # warm fill from the front-left
	hearth.light_color = TORCH
	hearth.light_energy = 0.6
	hearth.omni_range = 9.0
	hearth.position = Vector3(-3.0, 2.2, 1.8)
	root.add_child(hearth)
	var key := SpotLight3D.new()          # soft key on the party's stage mark
	key.light_color = Color(1.0, 0.95, 0.88)
	key.light_energy = 2.4
	key.spot_range = 10.0
	key.spot_angle = 40.0
	key.shadow_enabled = true
	root.add_child(key)
	key.look_at_from_position(Vector3(-2.2, 4.2, 3.0), Vector3(0, 0.8, -2.0))


## 1D colour-correction curve: lifted, blue-tinted blacks -> clean neutral mids -> warm cream highlights.
static func lut() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	g.colors = PackedColorArray([Color(0.1, 0.1, 0.22), Color(0.24, 0.24, 0.38), Color(0.53, 0.52, 0.55),
		Color(0.85, 0.83, 0.76), Color(1.0, 0.99, 0.92)])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


## Anime sky for windows: deep blue at the top to pale cyan at the horizon.
static func sky_material() -> StandardMaterial3D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.98, 0.98, 0.95), Color(0.62, 0.82, 1.0), Color(0.3, 0.55, 0.95)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 1)
	t.fill_to = Vector2(0, 0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = t
	m.emission_enabled = true
	m.emission_texture = t
	m.emission_energy_multiplier = 0.35
	return m
