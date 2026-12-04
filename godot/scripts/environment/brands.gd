class_name Brands
## Branded real-world locations in the city: the Aramco fuel station (one in the whole world) and,
## later, the restaurants. Signage is text-based in each brand's colours (no reproduced logo artwork).
## Everything is batched into the block's MeshBatch; signs are Label3D; collision via World.add_box.

const ARAMCO_BLUE := Color("#0078c1")
const ARAMCO_GREEN := Color("#7ab800")
const ARAMCO_NAVY := Color("#14325c")

static var lights: Array = []   # [Light3D, energy] switched on at night by World.set_night

static func _lbl(W, text: String, pos: Vector3, ry: float, height: float, col: Color, font: Font = null, max_w := 0.0) -> Label3D:
	var l: Label3D = W._label(text, pos, ry, 96, col, Color(0, 0, 0, 0), W, font if font else W.font_ar)
	l.pixel_size = height / 96.0
	if max_w > 0:
		var w: float = l.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * l.pixel_size
		if w > max_w:
			l.pixel_size *= max_w / w
	W.sign_labels.append(l)
	return l

static func _glow(W, col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.0
	W.night_mats.append([m, energy])
	return m

## Driveway: a dropped kerb (concrete apron across the sidewalk + a ramp over the kerb edge).
## axis "x": the kerb runs along z at x = edge (road on side `out`), the opening spans z0..z1.
static func driveway(W, B: MeshBatch, axis: String, edge: float, out: float, a0: float, a1: float) -> void:
	var mid := (a0 + a1) / 2
	var w := a1 - a0
	if axis == "x":
		B.quad_y(W.M.concrete, minf(edge, edge - out * 3.5), a0, maxf(edge, edge - out * 3.5), a1, 0.159, Color("#d4d0c8"), 2.0)
		B.box(W.M.concrete, Vector3(edge + out * 0.45, 0.09, mid), Vector3(1.0, 0.03, w), Color("#cfcac0"), 0.0, Vector2.ZERO, Basis(Vector3.FORWARD, out * 0.16))
	else:
		B.quad_y(W.M.concrete, a0, minf(edge, edge - out * 3.5), a1, maxf(edge, edge - out * 3.5), 0.159, Color("#d4d0c8"), 2.0)
		B.box(W.M.concrete, Vector3(mid, 0.09, edge + out * 0.45), Vector3(w, 0.03, 1.0), Color("#cfcac0"), 0.0, Vector2.ZERO, Basis(Vector3.RIGHT, -out * 0.16))
	# yellow/black kerb-end markers
	for e in [a0, a1]:
		var p := Vector3(edge, 0.2, e) if axis == "x" else Vector3(e, 0.2, edge)
		B.box(W.M.plain, p, Vector3(0.32, 0.08, 0.32), Color("#f2c200"))

# ------------------------------------------------------------------ Aramco
## The only Aramco station in the city: north-east corner of block (0,1), on Al-Takhassusi St
## (x = -105) and King Abdullah Rd (z = -105), opposite the municipality HQ gate.
static func aramco(W, B: MeshBatch, cx: float, cz: float) -> void:
	var y := 0.16
	var fx0 := cx - 13.0
	var fx1 := cx + 24.5
	var fz0 := cz - 24.5
	var fz1 := cz - 0.5
	# forecourt slab (light concrete) with expansion joints
	B.quad_y(W.M.concrete, fx0, fz0, fx1, fz1, y, Color("#ece4d6"), 3.0)
	var jx := fx0 + 4.0
	while jx < fx1:
		B.box(W.M.plain, Vector3(jx, y + 0.002, (fz0 + fz1) / 2), Vector3(0.03, 0.004, fz1 - fz0), Color("#b9b5ad"))
		jx += 4.0
	# kerb around the forecourt where it meets the rest of the block
	B.box(W.M.concrete, Vector3(fx0 - 0.1, y + 0.06, (fz0 + fz1) / 2), Vector3(0.2, 0.14, fz1 - fz0), Color("#cfcac0"))
	B.box(W.M.concrete, Vector3((fx0 + fx1) / 2, y + 0.06, fz1 + 0.1), Vector3(fx1 - fx0, 0.14, 0.2), Color("#cfcac0"))
	# driveways: in from King Abdullah Rd (north) and Al-Takhassusi St (east), out onto Al-Takhassusi St
	var east := cx + 28.0
	var north := cz - 28.0
	driveway(W, B, "x", east, 1.0, cz - 19.0, cz - 12.0)
	driveway(W, B, "x", east, 1.0, cz - 6.0, cz - 0.6)
	driveway(W, B, "z", north, -1.0, cx + 3.0, cx + 10.0)
	# painted arrows (in / out)
	for a in [[east - 4.6, cz - 15.5, -PI / 2], [east - 4.6, cz - 3.3, PI / 2], [cx + 6.5, north + 4.6, 0.0]]:
		var bb := Basis(Vector3.UP, a[2])
		B.box(W.M.mark, Vector3(a[0], y + 0.004, a[1]), Vector3(0.25, 0.004, 1.6), Color("#f4f4f2"), a[2])
		for s in [-1, 1]:
			B.box(W.M.mark, Vector3(a[0], y + 0.004, a[1]) + bb * Vector3(s * 0.25, 0, 0.75), Vector3(0.18, 0.004, 0.8), Color("#f4f4f2"), a[2] + s * 0.7)

	# ---- canopy over two pump islands (islands run north-south) ----
	var c0 := Vector3(cx + 13.5, 0, cz - 15.0)    # canopy centre
	var cw := 16.0
	var cd := 18.0
	var top := 6.2
	var islands := [cx + 9.5, cx + 17.0]
	var iz0 := c0.z - 4.6
	var iz1 := c0.z + 4.6
	for ix in islands:
		# raised island: concrete with yellow-black nosing at both ends
		B.box(W.M.concrete, Vector3(ix, y + 0.1, c0.z), Vector3(1.5, 0.2, iz1 - iz0), Color("#e4e1da"))
		B.box(W.M.plain, Vector3(ix, y + 0.205, c0.z), Vector3(1.3, 0.01, iz1 - iz0 - 0.2), Color("#9aa0a6"))
		for e in [iz0, iz1]:
			B.box(W.M.plain, Vector3(ix, y + 0.1, e), Vector3(1.52, 0.21, 0.25), Color("#f2c200"))
			for b in 2:
				B.add_mesh(U.cyl(0.11, 0.11, 0.95, 10), W.M.plain, Transform3D(Basis.IDENTITY, Vector3(ix + (b - 0.5) * 0.9, y + 0.48, e + signf(e - c0.z) * 0.55)), Color("#f2c200"))
				W.add_cyl(ix + (b - 0.5) * 0.9, e + signf(e - c0.z) * 0.55, 0.12, 1.2)
		# canopy columns (white, blue skirt) at the island ends
		for cz2 in [iz0 + 0.55, iz1 - 0.55]:
			B.add_mesh(U.cyl(0.26, 0.26, top - 0.3, 14), W.M.plain, Transform3D(Basis.IDENTITY, Vector3(ix, (top - 0.3) / 2, cz2)), Color("#f4f6f7"))
			B.add_mesh(U.cyl(0.3, 0.3, 0.9, 14), W.M.plain, Transform3D(Basis.IDENTITY, Vector3(ix, y + 0.65, cz2)), ARAMCO_BLUE)
		# two dispensers per island + a payment terminal between them
		for k in 2:
			_dispenser(W, B, Vector3(ix, y + 0.2, c0.z + (k - 0.5) * 3.3))
		_pay_terminal(W, B, Vector3(ix, y + 0.2, c0.z))
		W.add_box(ix - 0.75, iz0, ix + 0.75, iz1, y + 2.3)
		# fire extinguisher & bin
		B.box(W.M.plain, Vector3(ix + 0.45, y + 0.5, iz0 + 1.1), Vector3(0.25, 0.55, 0.2), Color("#c8201c"))
		B.add_mesh(U.cyl(0.18, 0.16, 0.6, 10), W.M.plain, Transform3D(Basis.IDENTITY, Vector3(ix - 0.4, y + 0.5, iz1 - 1.1)), Color("#5e6b72"))
	# roof slab, underside panels, fascia with the brand stripes
	B.box(W.M.plain, c0 + Vector3(0, top + 0.45, 0), Vector3(cw, 0.9, cd), Color("#f2f4f5"))
	var under := _glow(W, Color("#f6f8ff"), 2.2)
	for i in 4:
		for j in 5:
			var p := c0 + Vector3(-cw / 2 + 2.0 + i * (cw - 4.0) / 3.0, top - 0.02, -cd / 2 + 2.0 + j * (cd - 4.0) / 4.0)
			B.box(under, p, Vector3(1.6, 0.04, 0.6), Color.WHITE)
	var fh := 1.25
	for f in [[0.0, -cd / 2, cw, PI], [0.0, cd / 2, cw, 0.0], [cw / 2, 0.0, cd, PI / 2], [-cw / 2, 0.0, cd, -PI / 2]]:
		var bas := Basis(Vector3.UP, f[3])
		var fp: Vector3 = c0 + Vector3(f[0], top + 0.45, f[1])
		var len: float = f[2] + 0.3
		B.box(W.M.plain, fp + bas * Vector3(0, 0, 0.08), Vector3(len, fh, 0.16), Color("#ffffff"), f[3])
		B.box(W.M.plain, fp + bas * Vector3(0, -fh / 2 + 0.11, 0.17), Vector3(len, 0.2, 0.02), ARAMCO_BLUE, f[3])
		B.box(W.M.plain, fp + bas * Vector3(0, -fh / 2 + 0.27, 0.17), Vector3(len, 0.1, 0.02), ARAMCO_GREEN, f[3])
		_lbl(W, "aramco", fp + bas * Vector3(-len * 0.16, 0.1, 0.19), f[3], 0.85, ARAMCO_NAVY, null, len * 0.42)
		_lbl(W, "أرامكو", fp + bas * Vector3(len * 0.24, 0.14, 0.19), f[3], 0.55, ARAMCO_NAVY, W.font_kufi, len * 0.3)
	W.add_box(c0.x - cw / 2, c0.z - cd / 2, c0.x + cw / 2, c0.z + cd / 2, top + 0.9, top)
	# canopy floodlights at night
	for p in [c0 + Vector3(-3.8, top - 0.3, 0), c0 + Vector3(3.8, top - 0.3, 0)]:
		var sl := SpotLight3D.new()
		sl.position = p
		sl.rotation.x = -PI / 2
		sl.spot_range = 9.0
		sl.spot_angle = 68.0
		sl.light_color = Color("#f2f5ff")
		sl.light_energy = 0.0
		sl.shadow_enabled = false
		W.add_child(sl)
		lights.append([sl, 3.0])

	# ---- price pylon at the corner, facing the junction ----
	var pp := Vector3(cx + 23.0, 0, cz - 23.0)
	var pr := PI / 4 + PI / 2
	var pb := Basis(Vector3.UP, pr)
	B.box(W.M.plain, pp + Vector3(0, 0.45, 0), Vector3(2.6, 0.6, 1.0), Color("#d9dde0"), pr)
	B.box(W.M.plain, pp + Vector3(0, 4.3, 0), Vector3(2.3, 7.4, 0.55), Color("#ffffff"), pr)
	B.box(W.M.plain, pp + Vector3(0, 7.3, 0) + pb * Vector3(0, 0, 0.29), Vector3(2.3, 1.4, 0.02), Color("#ffffff"), pr)
	B.box(W.M.plain, pp + Vector3(0, 6.45, 0) + pb * Vector3(0, 0, 0.29), Vector3(2.3, 0.14, 0.02), ARAMCO_BLUE, pr)
	B.box(W.M.plain, pp + Vector3(0, 6.3, 0) + pb * Vector3(0, 0, 0.29), Vector3(2.3, 0.07, 0.02), ARAMCO_GREEN, pr)
	_lbl(W, "aramco", pp + Vector3(0, 7.45, 0) + pb * Vector3(0, 0, 0.31), pr, 0.55, ARAMCO_NAVY, null, 2.0)
	_lbl(W, "أرامكو", pp + Vector3(0, 6.92, 0) + pb * Vector3(0, 0, 0.31), pr, 0.42, ARAMCO_NAVY, W.font_kufi, 1.6)
	var panel := _glow(W, Color("#0f1a24"), 0.0)
	var prices := [["91", "2.18", Color("#2e9d3a")], ["95", "2.33", Color("#c8201c")], ["ديزل", "1.66", Color("#e0a800")]]
	for i in prices.size():
		var rowy := 5.6 - i * 1.0
		var rp := pp + Vector3(0, rowy, 0) + pb * Vector3(0, 0, 0.29)
		B.box(W.M.plain, rp + pb * Vector3(-0.62, 0, 0), Vector3(0.9, 0.78, 0.02), prices[i][2], pr)
		B.box(panel, rp + pb * Vector3(0.48, 0, 0), Vector3(1.15, 0.78, 0.02), Color.WHITE, pr)
		_lbl(W, prices[i][0], rp + pb * Vector3(-0.62, 0.0, 0.03), pr, 0.42, Color.WHITE, W.font_ar, 0.8)
		var d := _lbl(W, prices[i][1], rp + pb * Vector3(0.48, 0.0, 0.03), pr, 0.5, Color("#ffb21a"), W.font_ar, 1.05)
		d.modulate = Color("#ffb21a")
	_lbl(W, "ريال / لتر  ·  SAR / L", pp + Vector3(0, 2.75, 0) + pb * Vector3(0, 0, 0.29), pr, 0.2, Color("#4a5560"), W.font_ar, 2.0)
	W.add_box(pp.x - 1.1, pp.z - 1.1, pp.x + 1.1, pp.z + 1.1, 8.0)

	# ---- convenience store + prayer room / restrooms, west of the forecourt ----
	var sx0 := cx - 12.5
	var sx1 := cx + 0.5
	var sz0 := cz - 23.5
	var sz1 := cz - 9.5
	var sh := 4.4
	var smid := Vector3((sx0 + sx1) / 2, 0, (sz0 + sz1) / 2)
	B.box(W.M.facade, smid + Vector3(0, y + sh / 2, 0), Vector3(sx1 - sx0, sh, sz1 - sz0), Color("#f1ede6"), 0.0, Vector2(4, 3.5))
	B.box(W.M.plain, smid + Vector3(0, y + sh + 0.35, 0), Vector3(sx1 - sx0 + 0.4, 0.7, sz1 - sz0 + 0.4), Color("#ffffff"))
	# shopfront faces east (towards the pumps): glazing, door, fascia + sign, canopy strip
	var fxp := sx1 + 0.02
	B.box(W.M.glass, Vector3(fxp, y + 1.45, smid.z), Vector3(0.06, 2.6, sz1 - sz0 - 2.0), Color("#bcd6e6"))
	for k in 6:
		B.box(W.M.metal, Vector3(fxp + 0.03, y + 1.45, sz0 + 1.0 + k * (sz1 - sz0 - 2.0) / 5.0), Vector3(0.08, 2.6, 0.08), Color("#6d757c"))
	B.box(W.M.plain, Vector3(fxp + 0.04, y + 1.2, smid.z), Vector3(0.05, 2.3, 1.8), Color("#2a3a45"))   # sliding door
	B.box(W.M.plain, Vector3(fxp + 0.06, y + 3.35, smid.z), Vector3(0.12, 0.95, sz1 - sz0), Color("#ffffff"))
	B.box(W.M.plain, Vector3(fxp + 0.13, y + 2.93, smid.z), Vector3(0.02, 0.12, sz1 - sz0), ARAMCO_BLUE)
	B.box(W.M.plain, Vector3(fxp + 0.13, y + 2.83, smid.z), Vector3(0.02, 0.06, sz1 - sz0), ARAMCO_GREEN)
	_lbl(W, "ميني ماركت", Vector3(fxp + 0.14, y + 3.5, smid.z + 2.6), PI / 2, 0.5, ARAMCO_NAVY, W.font_ar, 4.5)
	_lbl(W, "MINI MARKET", Vector3(fxp + 0.14, y + 3.48, smid.z - 2.8), PI / 2, 0.36, ARAMCO_NAVY, W.font_ar, 4.5)
	B.box(W.M.plain, Vector3(fxp + 1.0, y + 2.75, smid.z), Vector3(2.0, 0.12, sz1 - sz0), Color("#e8ebee"))
	# shelves / fridge glow seen through the glass
	var fridge := _glow(W, Color("#dff3ff"), 1.2)
	for k in 3:
		B.box(W.M.plain, Vector3(fxp - 2.5 - k * 2.6, y + 0.9, smid.z), Vector3(0.6, 1.6, sz1 - sz0 - 5.0), Color("#d6d0c4"))
	B.box(fridge, Vector3(sx0 + 0.4, y + 1.2, smid.z), Vector3(0.6, 2.1, sz1 - sz0 - 3.0), Color.WHITE)
	# side facing King Abdullah Rd: sign with the brand
	_lbl(W, "aramco", Vector3(smid.x - 2.5, y + 3.5, sz0 - 0.03), PI, 0.7, ARAMCO_NAVY, null, 5.0)
	_lbl(W, "أرامكو", Vector3(smid.x + 3.0, y + 3.5, sz0 - 0.03), PI, 0.6, ARAMCO_NAVY, W.font_kufi, 4.0)
	W.add_box(sx0, sz0, sx1, sz1, y + sh + 0.7)
	# prayer room & restrooms annex (every Saudi station has one)
	var ax0 := sx0
	var ax1 := sx0 + 7.0
	var az0 := sz1 + 1.5
	var az1 := sz1 + 6.5
	B.box(W.M.facade, Vector3((ax0 + ax1) / 2, y + 1.6, (az0 + az1) / 2), Vector3(ax1 - ax0, 3.2, az1 - az0), Color("#efe6d6"), 0.0, Vector2(4, 3.5))
	B.box(W.M.plain, Vector3((ax0 + ax1) / 2, y + 3.3, (az0 + az1) / 2), Vector3(ax1 - ax0 + 0.3, 0.25, az1 - az0 + 0.3), Color("#ffffff"))
	for dd in [[ax0 + 1.6, "مصلى", "PRAYER ROOM", Color("#0f6b45")], [ax0 + 5.2, "دورات مياه", "RESTROOMS", Color("#2c5d8a")]]:
		B.box(W.M.wood if W.M.has("wood") else W.M.plain, Vector3(dd[0], y + 1.1, az0 - 0.02), Vector3(1.0, 2.1, 0.06), Color("#7a5634"))
		W.sign_board(Vector3(dd[0], y + 2.6, az0 - 0.08), PI, 2.0, 0.6, dd[1], dd[2], dd[3], Color.WHITE, true)
	W.add_box(ax0, az0, ax1, az1, y + 3.4)
	# customer parking in front of the store (nose-in bays)
	for k in 6:
		var bz := sz0 + 0.6 + k * 2.7
		B.box(W.M.mark, Vector3(sx1 + 3.0, y + 0.004, bz), Vector3(5.0, 0.004, 0.12), Color("#f4f4f2"))
	B.box(W.M.mark, Vector3(sx1 + 5.5, y + 0.004, sz0 + 0.6 + 2.5 * 2.7), Vector3(0.12, 0.004, 13.5), Color("#f4f4f2"))
	for k in 5:
		B.box(W.M.concrete, Vector3(sx1 + 1.0, y + 0.07, sz0 + 1.95 + k * 2.7), Vector3(0.35, 0.14, 1.6), Color("#bdb8ae"))   # wheel stops
	# air & water post, ice chest, gas cylinder cage
	B.box(W.M.plain, Vector3(cx + 2.5, y + 0.75, cz - 3.0), Vector3(0.4, 1.5, 0.3), ARAMCO_BLUE)
	B.box(W.M.plain, Vector3(cx + 2.5, y + 1.25, cz - 2.84), Vector3(0.3, 0.3, 0.02), Color("#0f1a24"))
	_lbl(W, "هواء · ماء", Vector3(cx + 2.5, y + 1.62, cz - 2.83), 0.0, 0.12, Color.WHITE, W.font_ar)
	W.add_box(cx + 2.25, cz - 3.2, cx + 2.75, cz - 2.8, y + 1.5)
	B.box(W.M.metal, Vector3(sx1 + 0.6, y + 0.6, sz1 - 0.9), Vector3(0.8, 1.2, 1.4), Color("#9aa3a8"))
	for k in 4:
		B.add_mesh(U.cyl(0.15, 0.15, 0.6, 10), W.M.plain, Transform3D(Basis.IDENTITY, Vector3(sx1 + 0.45 + (k % 2) * 0.3, y + 0.32, sz1 - 1.3 + (k / 2) * 0.6)), Color("#d9d9d9"))
	W.add_box(sx1 + 0.2, sz1 - 1.6, sx1 + 1.0, sz1 - 0.2, y + 1.2)

static func _dispenser(W, B: MeshBatch, p: Vector3) -> void:
	B.box(W.M.plain, p + Vector3(0, 0.12, 0), Vector3(0.9, 0.24, 1.25), Color("#cfd4d8"))
	B.box(W.M.plain, p + Vector3(0, 1.05, 0), Vector3(0.62, 1.65, 1.1), Color("#f7f8f9"))
	B.box(W.M.plain, p + Vector3(0, 1.98, 0), Vector3(0.66, 0.26, 1.14), ARAMCO_BLUE)
	B.box(W.M.plain, p + Vector3(0, 1.82, 0), Vector3(0.665, 0.06, 1.145), ARAMCO_GREEN)
	for s in [-1, 1]:
		var f := p + Vector3(s * 0.32, 0, 0)
		B.box(W.M.plain, f + Vector3(s * 0.005, 1.45, 0), Vector3(0.02, 0.42, 0.62), Color("#0f1a24"))        # display
		B.box(W.M.plain, f + Vector3(s * 0.012, 1.55, 0), Vector3(0.01, 0.1, 0.5), Color("#79d17a"))
		B.box(W.M.plain, f + Vector3(s * 0.012, 1.4, 0), Vector3(0.01, 0.08, 0.5), Color("#ffb21a"))
		var cols := [Color("#2e9d3a"), Color("#c8201c"), Color("#e0a800")]
		for k in 3:
			var hz := -0.35 + k * 0.35
			B.box(W.M.plain, f + Vector3(s * 0.03, 0.95, hz), Vector3(0.06, 0.24, 0.16), cols[k])       # grade button / holster
			B.add_mesh(U.cyl(0.03, 0.03, 0.22, 6), W.M.plain, Transform3D(Basis(Vector3.FORWARD, s * 0.5), f + Vector3(s * 0.1, 0.95, hz)), Color("#1d1f21"))
			# hose loop
			B.add_mesh(U.cyl(0.018, 0.018, 0.7, 5), W.M.plain, Transform3D(Basis(Vector3.FORWARD, s * 0.12), f + Vector3(s * 0.08, 0.55, hz)), Color("#1d1f21"))
	_lbl(W, "91  ·  95  ·  ديزل", p + Vector3(0.0, 1.98, 0.575), 0.0, 0.11, Color.WHITE, W.font_ar, 0.6)
	_lbl(W, "91  ·  95  ·  ديزل", p + Vector3(0.0, 1.98, -0.575), PI, 0.11, Color.WHITE, W.font_ar, 0.6)

static func _pay_terminal(W, B: MeshBatch, p: Vector3) -> void:
	B.box(W.M.plain, p + Vector3(0, 0.6, 0), Vector3(0.3, 1.2, 0.3), Color("#5e6b72"))
	B.box(W.M.plain, p + Vector3(0, 1.35, 0), Vector3(0.42, 0.42, 0.24), Color("#2b3238"))
	for s in [-1, 1]:
		B.box(W.M.plain, p + Vector3(s * 0.215, 1.42, 0), Vector3(0.01, 0.18, 0.16), Color("#7fc8ff"))
		B.box(W.M.plain, p + Vector3(s * 0.215, 1.24, 0), Vector3(0.01, 0.08, 0.12), Color("#9aa3a8"))
