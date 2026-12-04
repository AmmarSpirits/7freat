shader_type spatial;
// HAFRIYAT characters: per-triangle painted colours (vertex colour, sRGB), material id in UV.y
// (1 skin, 2 hi-vis fabric, 3 retro-reflective tape, 4 hair, 5 hands, 6 glossy hard hat, 7 cloth, 8 eyes,
// 9 shemagh: red-and-white weave drawn here from UV2 = cylindrical coordinates around the head),
// roughness in UV.x. Soft wrap lighting on skin and a gentle rim keep the stylised look readable.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float gloves : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glove_color : source_color = vec3(1.0, 0.48, 0.1);
uniform float night = 0.0;
uniform float flash = 0.0;   // hurt flash

varying float mat_id;
varying float rough;

vec3 to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void vertex() {
	mat_id = floor(UV.y * 10.0 + 0.5);
	rough = UV.x;
}

void fragment() {
	vec3 col = to_linear(COLOR.rgb);
	float r = rough;
	float spec = 0.45;
	if (mat_id == 5.0 && gloves > 0.5) {
		col = to_linear(glove_color);
		r = 0.8;
	}
	if (mat_id == 9.0) {
		vec2 cell = UV2 / 0.0125;
		vec2 g = fract(cell);
		vec2 id = floor(cell);
		vec2 aa = fwidth(cell) * 1.2;
		float lx = smoothstep(0.17 - aa.x, 0.17 + aa.x, g.x) * smoothstep(0.17 - aa.y, 0.17 + aa.y, g.y);
		float dot_ = 1.0 - smoothstep(0.16, 0.16 + aa.x + 0.02, max(abs(g.x - 0.585), abs(g.y - 0.585)));
		float red = lx * (1.0 - dot_ * step(0.5, mod(id.x + id.y, 2.0)));
		col = mix(to_linear(vec3(0.95, 0.94, 0.91)), col, red);
	}
	if (mat_id == 8.0) {
		spec = 0.7;
	}
	if (mat_id == 4.0) {
		spec = 0.3;
	}
	ALBEDO = col;
	ROUGHNESS = r;
	SPECULAR = spec;
	if (mat_id == 2.0) {
		EMISSION = col * (0.06 + night * 0.18);
	} else if (mat_id == 3.0) {
		EMISSION = col * night * 0.55;
		METALLIC = 0.2;
	}
	if (mat_id == 1.0 || mat_id == 5.0) {
		SSS_STRENGTH = 0.0;
		BACKLIGHT = vec3(0.12, 0.05, 0.03);
	}
	RIM = 0.25;
	RIM_TINT = 0.45;
	EMISSION += vec3(0.9, 0.08, 0.04) * flash;
}
