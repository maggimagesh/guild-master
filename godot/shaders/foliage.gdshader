shader_type spatial;
// Tree leaves and bushes (alpha cut-outs): cel-lit, double-sided, swaying in the same breeze as the grass.
// Sway grows with height above the model's origin, so trunks stay planted and canopies move.
render_mode cull_disabled;   // object space: sway grows with the vertex height in the model

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cut = 0.5;
uniform vec3 wind_dir = vec3(1.0, 0.0, 0.35);
uniform float wind = 0.05;
uniform vec3 shade : source_color = vec3(0.5, 0.6, 0.85);

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	float t = TIME * 1.3 + root.x * 0.2 + root.z * 0.15;
	float flutter = sin(TIME * 5.0 + VERTEX.x * 3.0 + VERTEX.z * 2.0) * 0.25;
	vec3 o = normalize(wind_dir) * wind * h * (sin(t) * 0.6 + 0.4 + flutter);
	VERTEX += o * 0.8;   // trees are uniformly scaled ~1: a world offset in model space is close enough
}

void fragment() {
	vec4 t = texture(albedo_tex, UV) * tint;
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(-0.1, 0.2, abs(dot(NORMAL, LIGHT)));
	if (LIGHT_IS_DIRECTIONAL) {
		lit = min(lit, smoothstep(0.25, 0.6, ATTENUATION));
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, vec3(1.0), lit);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * mix(shade, vec3(1.0), lit);
	}
}
