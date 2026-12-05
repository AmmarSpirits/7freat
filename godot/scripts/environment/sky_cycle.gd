class_name SkyCycle
extends Node
## Day/night cycle for Al Rimal: sun path (rises east ~06:00, sets west ~18:00), sky gradient keys
## (dawn / noon / golden hour / Maghrib / night), moon & stars, fog, ambient light, emissive windows,
## and a pool of real street-lamp lights placed at the lamps nearest the camera after dark.
## "dread" (monster missions) darkens the sky, thickens fog and drains the colour.

var env: Environment
var env_node: WorldEnvironment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var night := 0.0
var lamp_lights: Array[OmniLight3D] = []
var _lamp_t := 0.0

# minute-of-day, sky top, horizon, sun colour, sun energy, ambient energy, night factor
const KEYS := [
	[0, "#050912", "#101a2c", "#8fa8d8", 0.16, 0.16, 1.0],
	[300, "#0b1428", "#2a2a40", "#8fa8d8", 0.16, 0.17, 1.0],
	[345, "#2b3d66", "#e39a6a", "#ffb070", 0.55, 0.30, 0.6],
	[420, "#3f7fcc", "#e6cfa2", "#ffe9c4", 2.0, 0.40, 0.0],
	[720, "#2a68c4", "#c3d3e0", "#fffaf0", 2.6, 0.44, 0.0],
	[1020, "#3a78c2", "#e8c99a", "#ffe0ae", 2.1, 0.40, 0.0],
	[1080, "#3a4a7a", "#f08a4a", "#ff9a50", 0.9, 0.36, 0.35],
	[1125, "#141d3a", "#5a3a50", "#9fb0e0", 0.16, 0.2, 0.85],
	[1200, "#060b18", "#141c30", "#8fa8d8", 0.16, 0.17, 1.0],
	[1440, "#050912", "#101a2c", "#8fa8d8", 0.16, 0.16, 1.0],
]

func setup(parent: Node3D) -> void:
	env_node = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://assets/shaders/sky.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	# clouds and the sun move slowly: spread the radiance update over frames instead of every frame
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# part of the ambient is warm bounce off the desert ground rather than blue sky (see update)
	env.ambient_light_sky_contribution = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX: filmic highlight roll-off without ACES's hue shifts (sunsets stay orange, not pink)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 10.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.6
	# screen-space indirect light (bounce): High preset only, see apply_quality
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.ssil_sharpness = 0.98
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.3
	env.fog_aerial_perspective = 0.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.16
	env.adjustment_contrast = 1.1
	env_node.environment = env
	parent.add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 170
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	# light_angular_distance (contact-hardening sun shadows) measured at ~1 ms GPU on every preset: off
	parent.add_child(sun)
	var cfg := ConfigFile.new()
	apply_quality(int(cfg.get_value("graphics", "quality", 2)) if cfg.load(I18n.SETTINGS) == OK else 2)
	for i in 10:
		var l := OmniLight3D.new()
		l.light_color = Color("#ffd9a0")
		l.omni_range = 16
		l.omni_attenuation = 1.3
		l.light_energy = 0
		l.shadow_enabled = false
		parent.add_child(l)
		lamp_lights.append(l)

func update(minute: float, focus: Vector3, dread: float, dt: float) -> float:
	var m := fposmod(minute, 1440.0)
	var a: Array = KEYS[0]
	var b: Array = KEYS[1]
	for i in KEYS.size() - 1:
		if m >= KEYS[i][0] and m <= KEYS[i + 1][0]:
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var t: float = (m - a[0]) / maxf(1.0, b[0] - a[0])
	night = lerpf(a[6], b[6], t)
	var dk := 1.0 - dread * 0.6
	var top := Color(a[1]).lerp(Color(b[1]), t) * dk
	var hor := Color(a[2]).lerp(Color(b[2]), t).lerp(Color("#1a1412"), dread * 0.75)
	var sc := Color(a[3]).lerp(Color(b[3]), t)
	# sun path: east (+x) at 06:00, overhead at noon, west at 18:00, tilted south (Al Rimal ~24.7°N)
	var ang := ((m - 360.0) / 720.0) * PI
	var sd := Vector3(cos(ang), sin(ang), 0.42).normalized()
	var is_night := sd.y < 0.02
	var ld := Vector3(-cos(ang), -sin(ang), -0.3).normalized() if is_night else sd
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("sun_color", Color.BLACK if is_night else sc)
	sky_mat.set_shader_parameter("stars", night * (1.0 - dread * 0.5))
	sky_mat.set_shader_parameter("moon_dir", -sd)
	sky_mat.set_shader_parameter("moon", 1.0 if is_night else 0.0)
	# light points from the sun (or moon) toward the focus
	var up := Vector3.UP if absf(ld.y) < 0.99 else Vector3.FORWARD
	sun.global_transform = Transform3D(Basis.looking_at(-Vector3(ld.x, maxf(ld.y, 0.15), ld.z).normalized(), up), focus)
	sun.light_color = sc if not is_night else Color("#9fb4e8")
	sun.light_energy = lerpf(a[4], b[4], t) * (1.0 - dread * 0.75)
	env.ambient_light_energy = lerpf(a[5], b[5], t) * 1.05 * (1.0 - dread * 0.7)
	env.ambient_light_color = Color("#c9a882").lerp(Color("#3a4766"), night) * (1.0 - dread * 0.5)
	sky_mat.set_shader_parameter("night_f", night)
	env.fog_light_color = hor
	env.fog_density = lerpf(0.0007 + night * 0.0014, 0.03, dread)
	env.adjustment_saturation = lerpf(1.16, 0.55, dread)
	env.tonemap_exposure = 1.0 + night * 0.35
	Game.world.set_night(night, dread)
	# street lamps nearest the camera become real lights after dark
	_lamp_t -= dt
	if _lamp_t <= 0:
		_lamp_t = 0.4
		var on := night > 0.3
		if on:
			var pts: Array = Game.world.lamp_pts.duplicate()
			pts.sort_custom(func(p, q): return p.distance_squared_to(focus) < q.distance_squared_to(focus))
			for i in lamp_lights.size():
				lamp_lights[i].global_position = pts[i] if i < pts.size() else Vector3(0, -50, 0)
		for l in lamp_lights:
			l.light_energy = (1.7 if on else 0.0) * (1.0 - dread * 0.8)
	return night

# ------------------------------------------------------------------ graphics quality
## 2 = High (full quality), 1 = Medium, 0 = Low (for weaker GPUs). Measured costs on the reference
## machine (HQ lobby, GPU time): 4x MSAA ≈ 0.7 ms, SSAO ≈ 0.2 ms; Low also renders 3D at 77 % with FSR.
var quality := 2

func apply_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if quality == 0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.77 if quality == 0 else 1.0
	vp.mesh_lod_threshold = [2.5, 1.5, 1.0][quality]
	env.ssao_enabled = quality > 0
	env.ssil_enabled = quality == 2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 120.0 if quality == 0 else 170.0
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][quality])

func set_quality(q: int) -> void:
	apply_quality(q)
	var cfg := ConfigFile.new()
	cfg.load(I18n.SETTINGS)
	cfg.set_value("graphics", "quality", quality)
	cfg.save(I18n.SETTINGS)
