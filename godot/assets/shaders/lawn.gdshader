// HAFRIYAT lawn: the grass texture in world space at two scales, with patchy colour variation
// (lusher and drier areas), faint mowing stripes and a darker edge where the turf meets the kerb.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 lush : source_color = vec3(0.36, 0.52, 0.2);
uniform vec3 dry : source_color = vec3(0.6, 0.6, 0.32);
uniform float stripe_w = 1.6;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz;
	vec3 t1 = texture(albedo_tex, p / 2.0).rgb;
	vec3 t2 = texture(albedo_tex, p / 5.3 + vec2(0.3, 0.7)).rgb;
	float lum = dot(mix(t1, t2, 0.4), vec3(0.3, 0.59, 0.11));
	float m = texture(macro_tex, p / 24.0).r;
	float d = smoothstep(0.55, 0.85, texture(macro_tex, p / 9.0 + vec2(0.4)).r);
	vec3 base = mix(lush, dry, d * 0.6) * mix(0.85, 1.1, m);
	// mowing stripes, alternating light/dark (grass laid one way, then the other)
	float st = step(0.5, fract(p.x / (stripe_w * 2.0)));
	base *= mix(0.93, 1.06, st);
	ALBEDO = base * (0.55 + lum * 0.9) * COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
	NORMAL_MAP = texture(normal_tex, p / 2.0).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	// a little sheen across the stripes when the light grazes
	BACKLIGHT = vec3(0.08, 0.12, 0.03);
}
