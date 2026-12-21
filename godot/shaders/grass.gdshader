shader_type spatial;
// Grass blades (one MultiMesh): coloured from the same painted ground they grow from, brighter toward the tips,
// swaying in a gusting breeze and bending away from the characters and the monster walking through them.
render_mode cull_disabled, shadows_disabled, world_vertex_coords;

#include "res://shaders/grass_colour.gdshaderinc"

uniform vec3 wind_dir = vec3(1.0, 0.0, 0.35);
uniform float wind = 0.22;
uniform vec4 actors[6];          // xyz = world position, w = push radius (0 = unused)
uniform vec3 shade : source_color = vec3(0.52, 0.6, 0.88);

varying vec3 base;
varying float tip;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	tip = UV.y;
	float bend = tip * tip;
	float gust = sin(TIME * 1.6 + root.x * 0.35 + root.z * 0.22) * 0.5 + 0.5;
	gust = gust * 0.7 + 0.3 * sin(TIME * 4.1 + root.x * 1.3 + root.z * 0.7);
	vec3 off = normalize(wind_dir) * wind * gust * bend;
	for (int i = 0; i < 6; i++) {
		vec3 to = root - actors[i].xyz;
		float r = actors[i].w;
		if (r > 0.0) {
			float k = 1.0 - smoothstep(0.0, r, length(to.xz));
			off += normalize(vec3(to.x, 0.0, to.z) + 1e-4) * k * 0.45 * bend;
			off.y -= k * 0.35 * (VERTEX.y - root.y);
		}
	}
	VERTEX += off;                     // world_vertex_coords: no per-vertex matrix inverse
	NORMAL = vec3(0.0, 1.0, 0.0);      // lit like the ground it grows from
	base = meadow(root.xz) * (0.9 + 0.2 * fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5));
}

void fragment() {
	ALBEDO = mix(base * 0.62, base * 1.32 + vec3(0.06, 0.07, 0.0), tip);
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(0.25, 0.6, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, vec3(1.0), lit) * max(dot(NORMAL, LIGHT), 0.35);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * 0.6;
	}
}
