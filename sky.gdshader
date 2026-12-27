shader_type sky;
uniform vec3 horizon = vec3(0.75, 0.06, 0.55);
uniform vec3 haze = vec3(0.05, 0.25, 0.75);
// Night sky: a glowing horizon band and twinkling stars.

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	float h = EYEDIR.y;
	vec3 col = mix(vec3(0.030, 0.010, 0.075), vec3(0.004, 0.004, 0.022), smoothstep(0.0, 0.7, abs(h)));
	col += horizon * exp(-abs(h) * 11.0) * 0.55;
	col += haze * exp(-abs(h - 0.12) * 6.0) * 0.18;
	if (!AT_CUBEMAP_PASS && h > 0.02) {
		vec3 p = EYEDIR * 70.0;
		vec3 cell = floor(p);
		float r = hash(cell);
		if (r > 0.90) {
			float d = length(fract(p) - 0.5);
			float twinkle = 0.65 + 0.35 * sin(TIME * 2.0 + r * 900.0);
			col += mix(vec3(0.6, 0.8, 1.0), vec3(1.0, 0.7, 0.95), fract(r * 91.0)) * smoothstep(0.22, 0.0, d) * twinkle * smoothstep(0.02, 0.2, h);
		}
	}
	COLOR = col;
}
