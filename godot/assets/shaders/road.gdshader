// HAFRIYAT asphalt: the tiled asphalt texture, de-tiled by blending a second rotated scale, plus
// large-scale tone variation (older grey vs newer dark resurfacing), darker polished wheel tracks in
// every lane of the city grid, and sealed (tar-filled) cracks. All in world space.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;   // smooth noise 0..1
uniform sampler2D crack_tex : filter_linear_mipmap, repeat_enable;   // cellular F2-F1: ~0 on cell edges
uniform float grid_p = 70.0;        // block pitch
uniform float grid_off = 35.0;      // road centre lines at x, z = grid_off + k * grid_p
uniform float city_half = 182.0;    // wheel tracks only on the city grid
uniform float lane_off = 3.5;       // lane centre from the road centre line

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float track_at(float o) {
	// two wheel tracks per lane, 1.7 m apart, only on the 14 m road
	float l = abs(abs(o) - lane_off);
	return smoothstep(0.42, 0.12, abs(l - 0.82)) * step(abs(o), 6.6);
}

void fragment() {
	vec2 p = wp.xz;
	vec2 uv1 = p / 8.0;
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / 19.0 + vec2(0.31, 0.17);
	float blend = smoothstep(0.3, 0.7, texture(macro_tex, p / 55.0 + vec2(0.37)).r);
	vec3 alb = mix(texture(albedo_tex, uv1).rgb, texture(albedo_tex, uv2).rgb, blend);
	// large-scale tone: patches of newer, darker asphalt and sun-bleached older surface
	float m = texture(macro_tex, p / 170.0).r;
	float fine = texture(macro_tex, p / 9.0 + vec2(0.11)).r;
	alb *= mix(0.8, 1.12, m) * mix(0.95, 1.05, fine) * COLOR.rgb;
	float track = 0.0;
	if (max(abs(p.x), abs(p.y)) < city_half) {
		vec2 o = mod(p - grid_off + grid_p * 0.5, grid_p) - grid_p * 0.5;
		track = max(track_at(o.x), track_at(o.y));
		track *= mix(0.6, 1.0, fine);
	}
	alb *= 1.0 - track * 0.24;
	// sealed cracks: thin dark tar lines, only in some areas
	float c = texture(crack_tex, p / 16.0).r;
	float where = smoothstep(0.42, 0.6, texture(macro_tex, p / 38.0 + vec2(0.71)).r);
	float crack = (1.0 - smoothstep(0.03, 0.08, c)) * where;
	alb = mix(alb, vec3(0.035, 0.035, 0.038), crack * 0.8);
	ALBEDO = alb;
	ROUGHNESS = clamp(0.92 - track * 0.2 - crack * 0.25, 0.0, 1.0);
	SPECULAR = 0.35;
	NORMAL_MAP = mix(texture(normal_tex, uv1).rgb, texture(normal_tex, uv2).rgb, blend);
	NORMAL_MAP_DEPTH = 0.45;   // grazing sun exaggerated the grain into dunes at 0.8
}
