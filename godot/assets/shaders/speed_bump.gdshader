shader_type spatial;
// The living speed bump: worn yellow/black hazard paint over coarse asphalt, with cracks that glow
// from inside (brighter when enraged or hurt). UV.x = metres along the bump, UV.y = 0 base .. 1 crest.
uniform float rage = 0.0;
uniform float hurt = 0.0;
uniform float glow = 0.35;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }
// distance to the nearest voronoi edge (crack lines)
float cracks(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float d1 = 8.0, d2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 o = vec2(h21(i + g), h21(i + g + 17.3));
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}
void fragment() {
	vec2 q = vec2(UV.x, UV.y * 1.9);
	float grain = fbm(q * 22.0);
	vec3 asphalt = mix(vec3(0.075, 0.075, 0.08), vec3(0.20, 0.195, 0.19), grain);
	// diagonal hazard stripes on the upper slope
	float stripe = step(0.5, fract((UV.x + UV.y * 0.7) / 0.9));
	vec3 paint = mix(vec3(0.05, 0.05, 0.05), vec3(0.93, 0.70, 0.08), stripe);
	float wear = smoothstep(0.66, 0.82, fbm(q * 3.1 + 4.0) + (1.0 - UV.y) * 0.18);
	float painted = step(0.22, UV.y) * (1.0 - wear);
	vec3 col = mix(asphalt, paint * (0.75 + 0.25 * grain), painted);
	// tyre scuffs along the crest
	col *= 1.0 - 0.35 * smoothstep(0.7, 1.0, UV.y) * smoothstep(0.45, 0.8, fbm(vec2(UV.x * 0.8, UV.y * 30.0)));
	float c = cracks(q * 2.6);
	float crack = 1.0 - smoothstep(0.015, 0.06, c);
	float crack_mask = smoothstep(0.35, 0.65, fbm(q * 1.3 + 9.0));
	crack *= crack_mask;
	col = mix(col, vec3(0.02), crack * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.55, painted);
	float g = glow + rage * 0.9 + hurt * 1.5;
	EMISSION = vec3(1.0, 0.28, 0.05) * crack * g * (0.7 + 0.3 * sin(TIME * (3.0 + rage * 6.0) + UV.x));
}
