// HAFRIYAT curtain-wall glazing for the office towers. By day: mirror-like glass over the tinted pane
// texture, each pane slightly tilted (normal map) so reflections break up pane by pane. At night: only
// a minority of offices stay lit, chosen per pane, per floor and per facade from a hash (whole floors
// busier or emptier), in warm / neutral / cool tints at varied brightness, instead of a repeating
// 70 % lit 2x2 pattern.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;          // emission energy, driven by the day/night cycle
uniform float lit_fraction = 0.3;

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));      // vertex tints are sRGB hex colours
	ALBEDO = texture(albedo_tex, UV).rgb * tint;
	METALLIC = 0.8;
	ROUGHNESS = 0.05;
	SPECULAR = 0.7;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	if (night > 0.001) {
		vec2 pane = floor(UV * 2.0);
		vec2 f = fract(UV * 2.0);
		// lit area inside a pane (inside the mullions / transom band, as glass_em had it)
		float inside = step(0.07, f.x) * step(f.x, 0.985) * step(0.09, f.y) * step(f.y, 0.985);
		// facade identity: tower position + which way the face looks
		vec2 face = floor(wp.xz / 24.0) * 7.0 + round(wn.xz) * 13.0;
		float floor_busy = hash(vec2(pane.y, 3.1) + face);
		float p = lit_fraction * mix(0.15, 2.0, floor_busy * floor_busy);
		float h = hash(pane + face * 1.7);
		float lit = step(h, p);
		float k = hash(pane * 1.3 + face + 5.0);
		vec3 col = k < 0.55 ? vec3(1.0, 0.83, 0.58) : (k < 0.85 ? vec3(1.0, 0.94, 0.82) : vec3(0.78, 0.88, 1.0));
		float bright = mix(0.55, 1.15, hash(pane + face + 9.0));
		EMISSION = col * inside * lit * bright * night;
	}
}
