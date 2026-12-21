// Lighting for the anime character shaders; uniforms and recolour live in anime_common.gdshaderinc.
#include "res://shaders/anime_common.gdshaderinc"

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = recolour(t.rgb);
	ALPHA_MODE
	EMISSION = recolour(texture(emission_tex, UV).rgb) * emission_energy;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float soft = mix(0.03, 0.25, face);
	float lit = smoothstep(-soft, soft, ndl - 0.05 + face * 0.35);
	if (LIGHT_IS_DIRECTIONAL) {
		lit = min(lit, mix(smoothstep(0.3, 0.6, ATTENUATION), 1.0, face * 0.5));
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, vec3(1.0), lit);
		float rim = smoothstep(0.62, 0.68, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)) * lit;
		SPECULAR_LIGHT += rim_color.rgb * rim_color.a * rim * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * mix(shade, vec3(1.0), lit);
	}
}
