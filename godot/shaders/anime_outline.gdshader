shader_type spatial;
// Anime line art: an inverted hull pushed out along the normal, coloured as a darker version of the surface
// under it (not flat black), constant width in pixels up close and thinner far away.
render_mode cull_front, unshaded, shadows_disabled;

#include "res://shaders/anime_common.gdshaderinc"
uniform vec4 line_tint : source_color = vec4(0.32, 0.24, 0.3, 1.0);
uniform float width = 1.6;         // pixels at 1080p

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 n = mat3(PROJECTION_MATRIX) * (mat3(MODELVIEW_MATRIX) * NORMAL);
	float w = width * clamp(4.0 / clip.w, 0.35, 1.0);   // thinner with distance so far crowds don't turn black
	clip.xy += normalize(n.xy + 1e-5) / VIEWPORT_SIZE * clip.w * w * (VIEWPORT_SIZE.y / 1080.0) * 2.0;
	POSITION = clip;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = recolour(t.rgb) * line_tint.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
}
