// Anime character shading (MToon-like): one crisp terminator, coloured shadow (the model's own shade colour),
// a thin rim light on the lit side, cast shadows from the sun, and a per-material recolour so stock models can
// wear the original art's palette (hue shift + saturation/value + tint, or replace for black/white parts).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, hint_default_black;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 shade = vec3(0.78, 0.72, 0.88);  // shadow colour = lit colour * shade
uniform float hue_shift = 0.0;                 // turns (0..1)
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
uniform vec2 hue_sel = vec2(0.0, 1.0);        // recolour only hues within (centre, half-width) turns; 1 = all
uniform float replace = 0.0;                   // 1 = recolour by luminance (black hair -> grey, white hoodie -> green)
uniform float face = 0.0;                      // 1 = faces: soft terminator, no self-shadow streaks
uniform float alpha_cut = 0.5;
uniform vec4 rim_color : source_color = vec4(1.0, 0.97, 0.92, 0.35);
uniform float emission_energy = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
vec3 recolour(vec3 c) {
	vec3 h = rgb2hsv(c);
	float dh = abs(fract(h.x - hue_sel.x + 0.5) - 0.5);
	float m = hue_sel.y >= 1.0 ? 1.0 : (1.0 - smoothstep(hue_sel.y * 0.7, hue_sel.y, dh)) * smoothstep(0.1, 0.22, h.y);
	vec3 o = hsv2rgb(vec3(fract(h.x + hue_shift * m), clamp(h.y * mix(1.0, sat_mul, m), 0.0, 1.0), h.z * mix(1.0, val_mul, m)));
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	o = mix(o, vec3(0.45 + 0.75 * l), replace);
	return o * tint.rgb;
}
