shader_type spatial;
// HAFRIYAT characters: per-triangle painted colours (vertex colour, sRGB), material id in UV.y
// (1 skin, 2 hi-vis fabric, 3 retro-reflective tape, 4 hair, 5 hands, 6 glossy hard hat, 7 cloth, 8 eyes,
// 9 shemagh: red-and-white weave drawn here from UV2 = cylindrical coordinates around the head,
// 10 football shirt, drawn per pixel from its rest position (x, y = UV2, z = UV.x): raglan sleeves,
//    three stripes, cuffs and collar from the kit colours, the torso print from the kit atlas),
// roughness in UV.x. Soft wrap lighting on skin and a gentle rim keep the stylised look readable.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float gloves : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glove_color : source_color = vec3(1.0, 0.48, 0.1);
uniform float night = 0.0;
uniform float flash = 0.0;   // hurt flash
uniform float lifeless = 0.0; // Cinematic Three's reveal: skin drained to a cartoon grey-green pallor
uniform float silhouette = 0.0; // Cinematic Three's catch: a figure against blinding headlights (dark, a hot rim of light)
// printed kit: atlas (left half front, right half back) over the rest-pose rect (x0, y0, x1, y1)
uniform sampler2D kit_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 kit_rect = vec4(-0.22, 0.84, 0.22, 1.56);
uniform float has_kit = 0.0;
uniform vec3 kit_sleeve : source_color = vec3(1.0);
uniform vec3 kit_stripe : source_color = vec3(1.0);
uniform vec3 kit_collar : source_color = vec3(1.0);
uniform vec3 kit_collar_line : source_color = vec3(1.0);
uniform vec3 kit_cuff : source_color = vec3(1.0);
uniform vec3 kit_cuff_line : source_color = vec3(1.0);
// the sculpt's rest skeleton (left upper arm: shoulder and elbow) and the sleeve length
const vec3 KIT_SH = vec3(0.215, 1.48, 0.0);
const vec3 KIT_EL = vec3(0.253, 1.193, -0.011);
const float KIT_SLEEVE = 0.2;

// 1 inside a band |d| < w, with a one-pixel soft edge
float kit_band(float d, float w) {
	float aa = max(fwidth(d), 1e-5);
	return 1.0 - smoothstep(w - aa, w + aa, abs(d));
}
float kit_step(float edge, float v) {
	float aa = max(fwidth(v), 1e-5);
	return smoothstep(edge - aa, edge + aa, v);
}

vec3 kit_color(vec3 p) {
	float ax = abs(p.x);
	vec3 ad = normalize(KIT_EL - KIT_SH);
	vec3 q = vec3(ax, p.y, p.z) - KIT_SH;
	float along = dot(q, ad);
	float perp = length(q - ad * along);
	// sleeve: the arm tube (outboard of the ribcage) or the raglan panel up to the collar
	float tube = kit_step(-0.02, along) * (1.0 - kit_step(KIT_SLEEVE + 0.02, along)) * (1.0 - kit_step(0.068, perp)) * kit_step(0.168, ax);
	float raglan = kit_step(0.0, (ax - 0.075) - (1.50 - p.y) * 0.5) * kit_step(1.28, p.y);
	float sleeve = max(tube, raglan);
	// the torso print: front or back half of the atlas (the side seam at z = 0)
	float u = (p.x - kit_rect.x) / (kit_rect.z - kit_rect.x);
	vec2 kuv = vec2(p.z >= 0.0 ? u * 0.5 : 0.5 + (1.0 - u) * 0.5, (kit_rect.w - p.y) / (kit_rect.w - kit_rect.y));
	vec3 col = texture(kit_tex, kuv).rgb;
	// sleeves with the three stripes over the shoulder and down the outside, and the cuff
	float arm_x = KIT_SH.x + (KIT_SH.y - p.y) * (KIT_EL.x - KIT_SH.x) / (KIT_SH.y - KIT_EL.y);
	float outer = max(kit_step(1.43, p.y), kit_step(arm_x + 0.004, ax)) * kit_step(0.08, ax);
	float stripes = max(max(kit_band(p.z + 0.022, 0.0068), kit_band(p.z, 0.0068)), kit_band(p.z - 0.022, 0.0068));
	float cuff = kit_step(KIT_SLEEVE - 0.03, along) * tube;
	vec3 sl = mix(kit_sleeve, kit_stripe, stripes * outer * (1.0 - cuff));
	sl = mix(sl, mix(kit_cuff, kit_cuff_line, kit_band(along - (KIT_SLEEVE - 0.015), 0.0035)), cuff);
	col = mix(col, sl, sleeve);
	// the collar band with its line
	float collar = kit_step(1.495, p.y);
	col = mix(col, mix(kit_collar, kit_collar_line, kit_band(p.y - 1.522, 0.005)), collar);
	return col;
}

varying flat float mat_id;   // flat: interpolation must not turn 10.0 into 9.99999 (the id picks the paint)
varying float rough;

vec3 to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void vertex() {
	mat_id = floor(UV.y * 10.0 + 0.5);
	rough = UV.x;     // the football shirt (mat 10) keeps its rest-pose z here instead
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
	if (mat_id == 10.0) {
		r = 0.58;
		spec = 0.42;
		if (has_kit > 0.5) {
			col = kit_color(vec3(UV2.x, UV2.y, rough));
		}
	}
	if (mat_id == 8.0) {
		spec = 0.7;
	}
	if (mat_id == 4.0) {
		spec = 0.3;
	}
	if (lifeless > 0.0 && (mat_id == 1.0 || mat_id == 5.0)) {
		float l = dot(col, vec3(0.3, 0.55, 0.15));
		col = mix(col, vec3(l * 0.86, l * 1.02, l * 0.9) + vec3(0.02, 0.035, 0.025), lifeless * 0.8);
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
	if (silhouette > 0.0) {
		// the light is all behind him: the front of him falls to black, the edges catch the glare
		ALBEDO = mix(ALBEDO, ALBEDO * 0.1, silhouette);
		EMISSION *= 1.0 - silhouette;
		SPECULAR = mix(SPECULAR, 0.0, silhouette);
		float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
		EMISSION += vec3(1.0, 0.82, 0.55) * edge * 0.9 * silhouette;
	}
}
