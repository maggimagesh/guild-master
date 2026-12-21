shader_type spatial;
// Painted meadow ground: large soft patches of warm and cool greens (world-space noise), rock on steep slopes,
// a trodden dirt circle where the battle happens, cel-lit like the characters (cool, saturated shade).

#include "res://shaders/grass_colour.gdshaderinc"
uniform vec3 rock : source_color = vec3(0.56, 0.55, 0.52);
uniform vec3 dirt : source_color = vec3(0.67, 0.53, 0.36);
uniform vec3 shade : source_color = vec3(0.52, 0.6, 0.88);
uniform vec3 arena = vec3(0.0, 0.0, -3.5);     // dirt circle centre (world)
uniform float arena_r = 2.1;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 c = meadow(wp.xz);
	float fine = texture(noise, wp.xz * 0.9).r;
	c *= 0.92 + fine * 0.16;
	float slope = 1.0 - wn.y;
	c = mix(c, rock * (0.85 + fine * 0.3), smoothstep(0.32, 0.45, slope + (fine - 0.5) * 0.1));
	float d = length(wp.xz - arena.xz) + (texture(noise, wp.xz * 0.6).r - 0.5) * 0.9;
	c = mix(dirt * (0.9 + fine * 0.2), c, smoothstep(arena_r - 0.25, arena_r + 0.25, d));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(-0.05, 0.12, dot(NORMAL, LIGHT));
	if (LIGHT_IS_DIRECTIONAL) {
		lit = min(lit, smoothstep(0.25, 0.6, ATTENUATION));
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, vec3(1.0), lit);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * mix(shade, vec3(1.0), lit);
	}
}
