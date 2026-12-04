// HAFRIYAT sky: gradient driven by the day/night cycle, sun disk + glow, stars and moon at night.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.23, 0.5, 0.82);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.84, 0.64);
uniform vec3 sun_color : source_color = vec3(1.0, 0.94, 0.75);
uniform float stars = 0.0;
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform float moon = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 c = mix(horizon_color, top_color, pow(h, 0.55));
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		c += sun_color * (pow(s, 1400.0) * 8.0 + pow(s, 12.0) * 0.25 + pow(s, 3.0) * 0.06);
	}
	vec3 sp = floor(d * 300.0);
	float st = step(0.9968, hash(sp)) * stars * smoothstep(0.02, 0.3, d.y);
	c += vec3(st) * (0.55 + 0.45 * hash(sp + 3.1));
	float m = max(dot(d, normalize(moon_dir)), 0.0);
	c += vec3(0.96, 0.94, 0.86) * smoothstep(0.99935, 0.99955, m) * moon * 1.6;
	c += vec3(0.35, 0.42, 0.6) * pow(m, 80.0) * moon * 0.25;
	if (d.y < 0.0) {
		c = horizon_color * 0.82;
	}
	COLOR = c;
}
