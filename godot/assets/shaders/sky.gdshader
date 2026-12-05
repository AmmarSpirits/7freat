// HAFRIYAT sky: gradient driven by the day/night cycle, sun disk + glow, stars and moon at night.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.23, 0.5, 0.82);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.84, 0.64);
uniform vec3 sun_color : source_color = vec3(1.0, 0.94, 0.75);
uniform float stars = 0.0;
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform float moon = 0.0;
uniform float cloud_cover = 0.42;      // 0 = clear, 1 = overcast
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.94);   // sunlit cloud tops
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.68, 0.78);  // cloud undersides
uniform float night_f = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(vec3(i, 0.0));
	float b = hash(vec3(i + vec2(1.0, 0.0), 0.0));
	float c = hash(vec3(i + vec2(0.0, 1.0), 0.0));
	float d = hash(vec3(i + vec2(1.0, 1.0), 0.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Desert-sky clouds on a flat layer: sparse fair-weather cumulus plus thin high cirrus streaks.
// Returns (density, lit factor).
vec2 clouds(vec3 d, vec3 sun_dir) {
	if (d.y <= 0.01) return vec2(0.0);
	vec2 uv = d.xz / (d.y + 0.06);
	vec2 wind = vec2(TIME * 0.004, TIME * 0.0015);
	float cu = fbm(uv * 0.9 + wind);
	float cover = mix(0.78, 0.48, cloud_cover);
	float dens = smoothstep(cover, cover + 0.22, cu);
	// cirrus: stretched noise, faint
	float ci = fbm(vec2(uv.x * 0.35, uv.y * 2.4) + wind * 2.0 + 13.0);
	dens = max(dens, smoothstep(0.58, 0.85, ci) * 0.35);
	// thin out towards the horizon (layer seen edge-on) and right overhead stays crisp
	dens *= smoothstep(0.02, 0.22, d.y);
	// lit: offset sample towards the sun (cheap self-shadow)
	float toward = fbm(uv * 0.9 + wind + sun_dir.xz * 0.35);
	float lit = clamp(1.0 - (toward - cu) * 3.0, 0.35, 1.0);
	return vec2(dens, lit);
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
	// clouds (drawn over stars and the sun glow, under the moon disk's halo)
	vec3 sdir = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	vec2 cl = clouds(d, sdir);
	if (cl.x > 0.0) {
		float sun_up = clamp(sdir.y * 4.0, 0.0, 1.0);
		vec3 lit_col = mix(cloud_shade * 0.25, cloud_light, sun_up * (1.0 - night_f));
		vec3 cc = mix(cloud_shade * mix(1.0, 0.18, night_f), lit_col, cl.y);
		// silver lining near the sun
		if (LIGHT0_ENABLED) {
			float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
			cc += sun_color * pow(s, 8.0) * 0.6 * (1.0 - cl.x);
		}
		c = mix(c, cc, cl.x * 0.92);
	}
	// warm dust band at the horizon (desert haze)
	c = mix(c, horizon_color * 1.05, exp(-h * 14.0) * 0.35 * (1.0 - night_f * 0.7));
	if (d.y < 0.0) {
		c = horizon_color * 0.82;
	}
	COLOR = c;
}
