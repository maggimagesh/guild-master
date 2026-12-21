shader_type sky;
// Anime open-world sky: deep saturated zenith fading to a bright, slightly warm horizon, a crisp sun with a soft
// halo, and painted cumulus clouds (sharp silhouettes, lit tops, cool lavender undersides) drifting slowly.

uniform vec3 zenith : source_color = vec3(0.13, 0.42, 0.95);
uniform vec3 horizon : source_color = vec3(0.68, 0.86, 1.0);
uniform vec3 ground : source_color = vec3(0.55, 0.66, 0.62);
uniform float cover = 0.5;        // higher = fewer clouds
uniform float drift = 0.006;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), 0.5));
	if (h < 0.0) col = mix(horizon, ground, clamp(-h * 5.0, 0.0, 1.0));
	vec3 sun = LIGHT0_DIRECTION;
	float sd = max(dot(d, sun), 0.0);
	col += LIGHT0_COLOR * (pow(sd, 6.0) * 0.08 + pow(sd, 64.0) * 0.25);
	if (!AT_CUBEMAP_PASS && h > 0.0) {
		vec2 uv = d.xz / (h + 0.18) * 0.9 + vec2(TIME * drift, TIME * drift * 0.4);
		float n = fbm(uv);
		float c = smoothstep(cover, cover + 0.06, n) * smoothstep(0.0, 0.12, h);
		float top = clamp((fbm(uv + sun.xz * 0.08) - n) * 6.0 + 0.6, 0.0, 1.0);   // lit side toward the sun
		vec3 cloud = mix(vec3(0.72, 0.76, 0.93), vec3(1.0, 0.99, 0.96), top);
		cloud += LIGHT0_COLOR * pow(sd, 12.0) * 0.25 * (1.0 - c * 0.5);              // silver lining near the sun
		col = mix(col, cloud, c);
	}
	col += LIGHT0_COLOR * smoothstep(0.99955, 0.99975, sd) * 6.0;               // sun disc (blooms)
	COLOR = col;
}
