// The meadow's painted colour at a world position, shared by the ground and the grass blades growing from it.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_a : source_color = vec3(0.36, 0.63, 0.24);
uniform vec3 grass_b : source_color = vec3(0.55, 0.74, 0.28);
uniform vec3 grass_c : source_color = vec3(0.27, 0.53, 0.25);

vec3 meadow(vec2 xz) {
	float n1 = textureLod(noise, xz * 0.018, 0.0).r;
	float n2 = textureLod(noise, xz * 0.09 + 0.37, 0.0).r;
	vec3 c = mix(grass_c, grass_a, smoothstep(0.32, 0.6, n1));
	return mix(c, grass_b, smoothstep(0.5, 0.78, n2) * 0.65);
}
