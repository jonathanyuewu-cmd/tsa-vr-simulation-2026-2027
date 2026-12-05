shader_type sky;
// Cheap procedural deep-space sky: twinkling star field + soft nebula bands.

uniform vec3 nebula_a : source_color = vec3(0.035, 0.012, 0.09);
uniform vec3 nebula_b : source_color = vec3(0.0, 0.06, 0.1);
uniform float star_density = 0.9965;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float stars(vec3 d, float scale, float threshold) {
	vec3 cell = floor(d * scale);
	float h = hash(cell);
	vec3 local = fract(d * scale) - 0.5;
	float core = smoothstep(0.32, 0.0, length(local));
	float twinkle = 0.45 + 0.55 * fract(h * 37.0); // static brightness variation (no TIME = cheap)
	return step(threshold, h) * core * twinkle;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float band = 0.5 + 0.5 * sin(d.x * 2.7 + sin(d.y * 4.1 + d.z * 1.3) * 1.7 + d.z * 2.1);
	vec3 col = mix(nebula_a, nebula_b, band);
	col *= 0.5 + 1.4 * band * band;
	float s = stars(d, 240.0, star_density) * 2.5 + stars(d, 90.0, 0.9985) * 4.0;
	vec3 tint = mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.85, 0.7), hash(floor(d * 240.0) + 3.0));
	COLOR = col + tint * s;
}
