shader_type spatial;
// Hearth fire: a billboard of scrolling noise shaped into tongues of flame, white-gold core to orange-red tips,
// bright enough (HDR) to bloom. A few crossed quads with different seeds make a full, flickering fire.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float seed = 0.0;
uniform float energy = 3.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], MODEL_MATRIX[1], vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, MODEL_MATRIX[1].xyz)), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * 2.2 + seed * 7.0;
	float n = vnoise(vec2(uv.x * 5.0 + seed * 3.0, uv.y * 4.0 + t)) * 0.6 + vnoise(vec2(uv.x * 11.0, uv.y * 9.0 + t * 1.7)) * 0.4;
	float h = 1.0 - uv.y;                                     // 0 at the base, 1 at the top
	float width = (1.0 - h) * 0.5 + 0.08;
	float shape = 1.0 - smoothstep(width * 0.6, width, abs(uv.x - 0.5) + (n - 0.5) * 0.25 * h);
	float body = shape * smoothstep(1.0, 0.25, h + (n - 0.5) * 0.55);
	vec3 col = mix(vec3(1.0, 0.25, 0.04), vec3(1.0, 0.62, 0.18), smoothstep(0.1, 0.5, body));
	col = mix(col, vec3(1.0, 0.95, 0.75), smoothstep(0.65, 0.95, body));
	ALBEDO = col * body * energy;
}
