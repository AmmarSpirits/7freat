shader_type spatial;
// Attack warning decal laid on the ground. UV.y = radial distance (0 centre .. 1 edge), UV.x = across.
// mode 0: disc (radial from the quad UV), 1: sector / strip (UV as given).
// `fill` grows from the centre to the edge while the attack winds up; the rim pulses faster near the end.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.18, 0.08, 1.0);
uniform float fill = 0.0;
uniform float alpha = 1.0;
uniform int mode = 0;
varying vec2 uvv;
void vertex() { uvv = UV; }
void fragment() {
	float r = mode == 0 ? length(uvv - 0.5) * 2.0 : uvv.y;
	float edge = mode == 0 ? 0.0 : min(uvv.x, 1.0 - uvv.x) * 2.0;
	if (r > 1.0) discard;
	float rim = smoothstep(0.90, 0.96, r) * (1.0 - smoothstep(0.985, 1.0, r));
	float side = mode == 0 ? 0.0 : (1.0 - smoothstep(0.0, 0.06, edge));
	float pulse = 0.65 + 0.35 * sin(TIME * mix(8.0, 26.0, fill));
	float inner = step(r, fill) * 0.38 + 0.12;
	float stripes = mode == 1 ? 0.0 : 0.06 * step(0.5, fract((uvv.x + uvv.y) * 9.0));
	float a = max(max(rim, side) * pulse, inner + stripes);
	ALBEDO = col.rgb * (1.0 + 1.6 * max(rim, side));
	ALPHA = clamp(a, 0.0, 1.0) * alpha;
}
