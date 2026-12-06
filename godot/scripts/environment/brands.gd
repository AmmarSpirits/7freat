class_name Brands
## Branded real-world locations in the city: the Aramco fuel station (one in the whole world) and,
## later, the restaurants. Signage is text-based in each brand's colours (no reproduced logo artwork).
## Everything is batched into the block's MeshBatch; signs are Label3D; collision via World.add_box.

const ARAMCO_BLUE := Color("#0078c1")
const ARAMCO_GREEN := Color("#7ab800")
const ARAMCO_NAVY := Color("#14325c")

static var lights: Array = []   # [Light3D, energy] switched on at night by World.set_night
static var placed: Array = []   # brand ids built into the world (each must appear exactly once)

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
	# keep street trees off the driveway (and a car's width either side of it)
	if axis == "x":
		W.tree_keepout.append(Rect2(minf(edge, edge - out * 4.0), a0 - 1.5, 4.0, a1 - a0 + 3.0))
	else:
		W.tree_keepout.append(Rect2(a0 - 1.5, minf(edge, edge - out * 4.0), a1 - a0 + 3.0, 4.0))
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
	placed.append("aramco")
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

# ------------------------------------------------------------------ restaurants
## A pad frame: origin on the lot edge in the middle of a block quadrant, local +z pointing out to
## the road, local x along the kerb. `qs` = which half of the edge (-1 / +1, in local x).
static func _frame(cx: float, cz: float, dir: Vector3, qs: float) -> Dictionary:
	var ang := atan2(dir.x, dir.z)
	var bas := Basis(Vector3.UP, ang)
	var o := Vector3(cx, 0, cz) + dir * 24.5 + bas * Vector3(qs * 12.25, 0, 0)
	return {"xf": Transform3D(bas, o), "ang": ang, "dir": dir, "cx": cx, "cz": cz}

## a printed / lit panel: a textured quad facing +z of the frame (turned by `face`)
static func _img(W, F: Dictionary, tex: Texture2D, p: Vector3, size: Vector2, face := 0.0, glow := 0.0) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.45
	if glow > 0.0:
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_energy_multiplier = glow
	q.material_override = m
	q.transform = F.xf * Transform3D(Basis(Vector3.UP, face), p)
	W.add_child(q)
	return q

static func _bx(B: MeshBatch, F: Dictionary, mat: Material, p: Vector3, size: Vector3, col: Color, extra := Basis.IDENTITY) -> void:
	B.box(mat, F.xf * p, size, col, F.ang, Vector2.ZERO, extra)

static func _cy(B: MeshBatch, F: Dictionary, mat: Material, p: Vector3, r: float, h: float, col: Color, seg := 10) -> void:
	B.add_mesh(U.cyl(r, r, h, seg), mat, Transform3D(Basis(Vector3.UP, F.ang), F.xf * p), col)

static func _tx(W, F: Dictionary, text: String, p: Vector3, h: float, col: Color, font: Font = null, max_w := 0.0, face := 0.0) -> Label3D:
	return _lbl(W, text, F.xf * p, F.ang + face, h, col, font, max_w)

static func _coll(W, F: Dictionary, x0: float, z0: float, x1: float, z1: float, h: float, y0 := 0.0) -> void:
	var a: Vector3 = F.xf * Vector3(x0, 0, z0)
	var b: Vector3 = F.xf * Vector3(x1, 0, z1)
	W.add_box(minf(a.x, b.x), minf(a.z, b.z), maxf(a.x, b.x), maxf(a.z, b.z), h, y0)

## street-lamp positions on a block's sidewalks (same pattern as World._street_furniture)
static func _lamps(cx: float, cz: float) -> Array:
	return [Vector3(cx - 8, 0, cz - 27.1), Vector3(cx + 20, 0, cz - 27.1), Vector3(cx + 27.1, 0, cz - 8), Vector3(cx + 27.1, 0, cz + 20),
		Vector3(cx - 22, 0, cz + 27.1), Vector3(cx + 6, 0, cz + 27.1), Vector3(cx - 27.1, 0, cz - 22), Vector3(cx - 27.1, 0, cz + 6)]

## Common pad: parking lot with bays and wheel stops, a dropped-kerb driveway placed clear of the street
## lamps, a paved apron in front of the shop. Returns the local x of the driveway centre.
static func _pad(W, B: MeshBatch, F: Dictionary, drive_thru: bool, hw := 6.0) -> float:
	var y := 0.16
	var inv: Transform3D = F.xf.affine_inverse()
	var lamp_x := []
	for l in _lamps(F.cx, F.cz):
		var q: Vector3 = inv * l
		if absf(q.z - 2.6) < 1.0 and absf(q.x) < 13.0:
			lamp_x.append(q.x)
	var dx := 0.0
	for cand in [0.0, -4.0, 4.0, -7.5, 7.5]:
		var ok := true
		for lx in lamp_x:
			if absf(lx - cand) < 4.6:
				ok = false
		if ok:
			dx = cand
			break
	# asphalt lot + paved shop apron
	var a: Vector3 = F.xf * Vector3(-11.9, 0, -11.0)
	var b: Vector3 = F.xf * Vector3(11.9, 0, 0)
	B.quad_y(W.M.asphalt, minf(a.x, b.x), minf(a.z, b.z), maxf(a.x, b.x), maxf(a.z, b.z), y, Color("#c9c9c9"), 6.0)
	a = F.xf * Vector3(-11.9, 0, -24.0)
	b = F.xf * Vector3(11.9, 0, -11.0)
	B.quad_y(W.M.sidewalk, minf(a.x, b.x), minf(a.z, b.z), maxf(a.x, b.x), maxf(a.z, b.z), y + 0.001, Color("#f1e9da"), 2.0)
	# bays: nose-in towards the shop, either side of the entrance
	var lanes := []
	if drive_thru:
		var side := -1.0 if dx > 0.5 else 1.0
		lanes = [-side * 9.45, side * (hw + 2.0)]
		for k in 2:
			for ai in 2:
				var z := -9.5 + ai * 3.0
				_bx(B, F, W.M.mark, Vector3(lanes[k], y + 0.005, z), Vector3(0.22, 0.004, 1.2), Color("#f4f4f2"))
				var tip := 1.0 if k == 1 else -1.0   # entry column points in, exit lane points out
				for sx in [-1, 1]:
					_bx(B, F, W.M.mark, Vector3(lanes[k] + sx * 0.22, y + 0.005, z + tip * 0.55), Vector3(0.12, 0.004, 0.6), Color("#f4f4f2"), Basis(Vector3.UP, sx * tip * 0.6))
	for k in 9:
		var x := -10.8 + k * 2.7
		_bx(B, F, W.M.mark, Vector3(x, y + 0.004, -8.4), Vector3(0.12, 0.004, 5.0), Color("#f4f4f2"))
		var clear := true
		for lx in lanes:
			if absf(x + 1.35 - lx) < 2.2:
				clear = false
		if k < 8 and absf(x + 1.35) > 2.0 and clear:
			_bx(B, F, W.M.concrete, Vector3(x + 1.35, y + 0.07, -10.4), Vector3(1.5, 0.14, 0.3), Color("#bdb8ae"))
	_bx(B, F, W.M.plain, Vector3(-1.35 + 1.35, y + 0.004, -8.4), Vector3(2.2, 0.004, 4.6), Color("#2f6fb3"))   # accessible bay
	# kerbed planting strip along the block-internal sides of the pad, with shrubs
	for s in [-1, 1]:
		_bx(B, F, W.M.concrete, Vector3(s * 12.0, y + 0.08, -12.0), Vector3(0.6, 0.16, 24.0), Color("#d6d0c4"))
	_bx(B, F, W.M.concrete, Vector3(0, y + 0.08, -23.9), Vector3(24.0, 0.16, 0.6), Color("#d6d0c4"))
	# driveway across the sidewalk
	var e: Vector3 = F.dir * 28.0 + Vector3(F.cx, 0, F.cz)
	var p0: Vector3 = F.xf * Vector3(dx - 3.2, 0, 0)
	var p1: Vector3 = F.xf * Vector3(dx + 3.2, 0, 0)
	if absf(F.dir.x) > 0.5:
		driveway(W, B, "x", e.x, signf(F.dir.x), minf(p0.z, p1.z), maxf(p0.z, p1.z))
	else:
		driveway(W, B, "z", e.z, signf(F.dir.z), minf(p0.x, p1.x), maxf(p0.x, p1.x))
	return dx

static func _pylon(W, B: MeshBatch, F: Dictionary, x: float, h: float, bg: Color, ar: String, en: String, fg: Color, accent: Color, ar_font: Font = null) -> void:
	var p := Vector3(x, 0, -1.6)
	_bx(B, F, W.M.stone, p + Vector3(0, 0.5, 0), Vector3(1.8, 1.0, 0.9), Color("#d8cbb4"))
	_bx(B, F, W.M.plain, p + Vector3(0, h / 2 + 0.5, 0), Vector3(0.35, h, 0.35), Color("#5a6066"))
	var sp := p + Vector3(0, h + 0.2, 0)
	# internally lit sign cabinet: the faces glow in the brand colour after dark
	_bx(B, F, _glow(W, bg, 0.9), sp, Vector3(3.0, 2.4, 0.5), Color.WHITE)
	_bx(B, F, W.M.metal, sp + Vector3(0, 1.24, 0), Vector3(3.08, 0.08, 0.58), Color("#3c4146"))
	_bx(B, F, W.M.metal, sp + Vector3(0, -1.24, 0), Vector3(3.08, 0.08, 0.58), Color("#3c4146"))
	for zz in [0.26, -0.26]:
		_bx(B, F, _glow(W, accent, 1.2), sp + Vector3(0, -1.05, zz), Vector3(3.0, 0.22, 0.02), Color.WHITE)
	for face in [0.0, PI]:
		var zz := 0.26 if face == 0.0 else -0.26
		_tx(W, F, ar, sp + Vector3(0, 0.35, zz), 0.85, fg, ar_font if ar_font else W.font_kufi, 2.7, face)
		_tx(W, F, en, sp + Vector3(0, -0.55, zz), 0.42, fg, W.font_ar, 2.7, face)
	_coll(W, F, x - 0.9, -2.1, x + 0.9, -1.1, h + 1.5)

## Glass shopfront along local z = zf (facing +z), from x0 to x1, with a door at xd.
## clear shop glazing (the city's M.glass is opaque tower glass with lit windows at night)
static var _shop_glass: StandardMaterial3D
static func shop_glass() -> StandardMaterial3D:
	if _shop_glass == null:
		_shop_glass = StandardMaterial3D.new()
		_shop_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shop_glass.albedo_color = Color(0.78, 0.88, 0.94, 0.16)
		_shop_glass.roughness = 0.05
		_shop_glass.metallic_specular = 0.9
		_shop_glass.vertex_color_use_as_albedo = false
	return _shop_glass

static func _front(W, B: MeshBatch, F: Dictionary, zf: float, x0: float, x1: float, xd: float, mull: Color, interior: Color) -> void:
	var y := 0.16
	_bx(B, F, shop_glass(), Vector3((x0 + x1) / 2, y + 1.55, zf + 0.02), Vector3(x1 - x0, 2.9, 0.06), Color.WHITE)
	var n := int((x1 - x0) / 1.6)
	for k in n + 1:
		_bx(B, F, W.M.metal, Vector3(x0 + k * (x1 - x0) / n, y + 1.55, zf + 0.06), Vector3(0.07, 2.9, 0.07), mull)
	_bx(B, F, W.M.metal, Vector3((x0 + x1) / 2, y + 3.0, zf + 0.06), Vector3(x1 - x0, 0.08, 0.08), mull)
	for sx in [-0.9, 0.0, 0.9]:
		_bx(B, F, W.M.metal, Vector3(xd + sx, y + 1.15, zf + 0.08), Vector3(0.06, 2.3, 0.06), mull)
	_bx(B, F, W.M.metal, Vector3(xd, y + 2.32, zf + 0.08), Vector3(1.86, 0.06, 0.06), mull)
	for sx in [-0.12, 0.12]:
		_bx(B, F, W.M.chrome if W.M.has("chrome") else W.M.metal, Vector3(xd + sx, y + 1.05, zf + 0.13), Vector3(0.03, 0.6, 0.03), Color("#c9ced2"))

## Restaurant shell with a real dining room behind the glass: solid back section (kitchen), a room of
## depth `D` between it and the shopfront, side walls and a solid band above the glazing.
static func _body(W, B: MeshBatch, F: Dictionary, hw: float, z0: float, z1: float, h: float, col: Color, D: float) -> float:
	var y := 0.16
	var zb := z1 - D
	_bx(B, F, W.M.facade, Vector3(0, y + h / 2, (z0 + zb) / 2), Vector3(hw * 2, h, zb - z0), col)
	for sx in [-1, 1]:
		_bx(B, F, W.M.facade, Vector3(sx * (hw - 0.15), y + h / 2, (zb + z1) / 2), Vector3(0.3, h, D), col)
	_bx(B, F, W.M.facade, Vector3(0, y + 3.05 + (h - 3.05) / 2, (zb + z1) / 2), Vector3(hw * 2, h - 3.05, D), col)
	# granite kick plinth around the solid walls (back and sides), proud of the render
	var gr := Color("#7d766c")
	_bx(B, F, W.M.stone, Vector3(0, y + 0.18, z0), Vector3(hw * 2 + 0.08, 0.36, 0.08), gr)
	for sx in [-1, 1]:
		_bx(B, F, W.M.stone, Vector3(sx * (hw + 0.0), y + 0.18, (z0 + z1) / 2), Vector3(0.08, 0.36, z1 - z0), gr)
	return zb

## Rooftop plant on the kitchen section: condenser units with fan grilles, a kitchen extract stack
## and a refrigerant duct run; `top` = roof surface height.
static func _roof_kit(W, B: MeshBatch, F: Dictionary, hw: float, z0: float, zb: float, top: float) -> void:
	var cz := (z0 + zb) / 2
	for k in 2:
		var x := -hw * 0.45 + k * 1.7
		_bx(B, F, W.M.metal, Vector3(x, top + 0.45, cz), Vector3(1.4, 0.9, 1.0), Color("#c9ccc8"))
		_cy(B, F, W.M.plain, Vector3(x, top + 0.91, cz), 0.38, 0.03, Color("#2b2e31"), 14)
		_bx(B, F, W.M.metal, Vector3(x, top + 0.06, cz), Vector3(1.5, 0.12, 1.1), Color("#6e7378"))
	_bx(B, F, W.M.metal, Vector3(-hw * 0.45 + 0.85, top + 0.12, cz - 0.7), Vector3(2.6, 0.2, 0.2), Color("#9aa0a5"))
	_cy(B, F, W.M.metal, Vector3(hw * 0.55, top + 0.8, cz), 0.25, 1.6, Color("#b9bec2"), 10)
	_cy(B, F, W.M.metal, Vector3(hw * 0.55, top + 1.68, cz), 0.4, 0.12, Color("#8d9296"), 10)

## Interior seen through the glass. S: floor, wall, counter, accent, menu (board colour), menu_fg, seat,
## heads ([ar, en] per menu board).
static func _interior(W, B: MeshBatch, F: Dictionary, x0: float, x1: float, zb: float, zf: float, S: Dictionary) -> void:
	var y := 0.16
	var w := x1 - x0
	_bx(B, F, W.M.plain, Vector3((x0 + x1) / 2, y + 0.02, (zb + zf) / 2), Vector3(w, 0.04, zf - zb), S.floor)
	_bx(B, F, W.M.plain, Vector3((x0 + x1) / 2, y + 1.5, zb + 0.02), Vector3(w, 3.0, 0.04), S.wall)
	for sx in [x0 + 0.02, x1 - 0.02]:
		_bx(B, F, W.M.plain, Vector3(sx, y + 1.5, (zb + zf) / 2), Vector3(0.04, 3.0, zf - zb), S.wall)
	_bx(B, F, W.M.plain, Vector3((x0 + x1) / 2, y + 3.02, (zb + zf) / 2), Vector3(w, 0.04, zf - zb), Color("#f4f2ee"))
	var lamp := _glow(W, Color("#fff6e8"), 1.6)
	for k in 2:
		_bx(B, F, lamp, Vector3((x0 + x1) / 2, y + 2.99, zb + (zf - zb) * (0.3 + k * 0.4)), Vector3(w - 1.0, 0.02, 0.18), Color.WHITE)
	# the dining room is lit at night (one shadowless light, switched by World.set_night)
	var ol := OmniLight3D.new()
	ol.position = F.xf * Vector3((x0 + x1) / 2, y + 2.7, (zb + zf) / 2)
	ol.omni_range = maxf(w, zf - zb) * 0.75
	ol.omni_attenuation = 0.8
	ol.light_color = Color("#fff1dc")
	ol.light_energy = 0.0
	ol.shadow_enabled = false
	W.add_child(ol)
	lights.append([ol, 2.2])
	# order counter along the back wall (left part) with tills, kitchen pass behind it
	var cx0 := x0 + 0.8
	var cx1 := x0 + 0.8 + w * 0.55
	var cz := zb + 1.0
	_bx(B, F, W.M.plain, Vector3((cx0 + cx1) / 2, y + 0.52, cz), Vector3(cx1 - cx0, 1.04, 0.7), S.counter)
	_bx(B, F, W.M.plain, Vector3((cx0 + cx1) / 2, y + 1.06, cz), Vector3(cx1 - cx0 + 0.06, 0.05, 0.76), S.accent)
	_bx(B, F, W.M.plain, Vector3((cx0 + cx1) / 2, y + 0.6, cz + 0.36), Vector3(cx1 - cx0, 0.18, 0.02), S.accent)
	var screen := _glow(W, Color("#cfe8ff"), 0.8)
	for k in 2:
		var tx := cx0 + 0.9 + k * 1.6
		_bx(B, F, W.M.plain, Vector3(tx, y + 1.16, cz + 0.1), Vector3(0.36, 0.14, 0.3), Color("#26292c"))
		_bx(B, F, screen, Vector3(tx, y + 1.36, cz + 0.12), Vector3(0.3, 0.2, 0.02), Color.WHITE, Basis(Vector3.RIGHT, -0.3))
	_bx(B, F, W.M.metal, Vector3((cx0 + cx1) / 2, y + 0.5, zb + 0.35), Vector3(cx1 - cx0, 1.0, 0.6), Color("#a9b0b5"))
	_bx(B, F, W.M.metal, Vector3((cx0 + cx1) / 2, y + 1.02, zb + 0.35), Vector3(cx1 - cx0, 0.04, 0.6), Color("#c9ced2"))
	# three glowing menu boards over the counter: heading + faux menu lines + a picture block
	var board := _glow(W, S.menu, 0.9)
	var bw := minf(1.7, (cx1 - cx0) / 3.0 - 0.15)
	for k in 3:
		var bx := cx0 + (cx1 - cx0) * (k + 0.5) / 3.0
		_bx(B, F, board, Vector3(bx, y + 2.35, zb + 0.06), Vector3(bw, 0.95, 0.04), Color.WHITE)
		var hd: Array = S.heads[k]
		_tx(W, F, "%s · %s" % [hd[0], hd[1]], Vector3(bx, y + 2.68, zb + 0.09), 0.13, S.menu_fg, W.font_ar, bw - 0.1)
		_bx(B, F, W.M.plain, Vector3(bx - bw * 0.22, y + 2.27, zb + 0.085), Vector3(bw * 0.4, 0.42, 0.01), S.accent)
		for r in 4:
			_bx(B, F, W.M.plain, Vector3(bx + bw * 0.2, y + 2.45 - r * 0.11, zb + 0.085), Vector3(bw * 0.42, 0.035, 0.01), S.menu_fg)
	# tables with chairs in the rest of the room and along the glazing
	var spots := []
	var x := cx1 + 1.0
	while x < x1 - 0.6:
		spots.append(Vector2(x, zb + 1.3))
		x += 1.5
	x = x0 + 1.0
	while x < x1 - 0.6:
		spots.append(Vector2(x, zf - 1.0))
		x += 1.7
	for sp in spots:
		_cy(B, F, W.M.plain, Vector3(sp.x, y + 0.74, sp.y), 0.36, 0.04, S.counter, 14)
		_cy(B, F, W.M.metal, Vector3(sp.x, y + 0.37, sp.y), 0.04, 0.72, Color("#4a4f54"), 6)
		for sz in [-1, 1]:
			_bx(B, F, W.M.plain, Vector3(sp.x, y + 0.45, sp.y + sz * 0.5), Vector3(0.42, 0.06, 0.4), S.seat)
			_bx(B, F, W.M.plain, Vector3(sp.x, y + 0.75, sp.y + sz * 0.7), Vector3(0.42, 0.55, 0.05), S.seat)
			_bx(B, F, W.M.metal, Vector3(sp.x, y + 0.22, sp.y + sz * 0.5), Vector3(0.05, 0.44, 0.05), Color("#4a4f54"))

static var drive_thrus: Array = []
static func _drive_thru(W, B: MeshBatch, F: Dictionary, side: float, bx1: float, col: Color, accent: Color, building_z0: float, building_z1: float, dx := 0.0) -> void:
	var y := 0.16
	var lx := side * (bx1 + 2.0)
	# lane paint + arrows from the back of the building to the front
	_bx(B, F, W.M.mark, Vector3(side * (bx1 + 3.9), y + 0.004, (building_z0 + 1.0 + building_z1) / 2), Vector3(0.12, 0.004, building_z1 - building_z0 + 1.0), Color("#f2c200"))
	for k in 3:
		var z := building_z0 + 1.5 + k * 3.2
		_bx(B, F, W.M.mark, Vector3(lx, y + 0.004, z), Vector3(0.22, 0.004, 1.2), Color("#f4f4f2"))
	# window with a small canopy
	var wz := building_z1 - 0.9
	_bx(B, F, W.M.glass, Vector3(side * (bx1 + 0.03), y + 1.4, wz), Vector3(0.06, 1.1, 1.4), Color("#c4dbe8"))
	_bx(B, F, W.M.plain, Vector3(side * (bx1 + 0.45), y + 2.4, wz), Vector3(0.9, 0.12, 2.0), col)
	# menu board + speaker post at the back corner, where the lane turns in
	var mz := building_z0 - 0.6
	var dt_node := DriveThru.new()
	dt_node.name = "DriveThru_" + str(placed[-1])
	dt_node.F = F
	dt_node.side = side
	dt_node.dx = dx
	dt_node.lane_x = lx
	dt_node.menu_z = mz
	dt_node.window_z = wz
	dt_node.back_z = (building_z0 - 23.6) / 2.0
	W.add_child(dt_node)
	drive_thrus.append(dt_node)
	_bx(B, F, W.M.plain, Vector3(side * (bx1 + 4.6), y + 1.4, mz), Vector3(0.25, 2.4, 2.2), Color("#262b30"))
	var menu := _glow(W, Color("#fff7e6"), 1.4)
	_bx(B, F, menu, Vector3(side * (bx1 + 4.45), y + 1.6, mz), Vector3(0.04, 1.6, 2.0), Color.WHITE)
	_bx(B, F, W.M.plain, Vector3(side * (bx1 + 4.44), y + 2.3, mz), Vector3(0.03, 0.3, 2.0), accent)
	_coll(W, F, side * (bx1 + 4.45) - 0.15, mz - 1.1, side * (bx1 + 4.75) + 0.15, mz + 1.1, y + 2.6)
	_bx(B, F, W.M.plain, Vector3(side * (bx1 + 4.6), y + 2.95, mz), Vector3(0.3, 0.5, 2.3), col)
	_tx(W, F, "خدمة السيارات · DRIVE THRU", Vector3(side * (bx1 + 4.6), y + 2.95, mz + 1.17), 0.2, Color.WHITE, W.font_ar, 2.1)

static func _queue(W, B: MeshBatch, F: Dictionary, x0: float, z: float, rows: int, belt: Color) -> void:
	var y := 0.16
	for r in rows:
		var zz := z + r * 1.1
		for k in 5:
			_cy(B, F, W.M.metal, Vector3(x0 + k * 1.3, y + 0.5, zz), 0.035, 1.0, Color("#c9ced2"), 8)
			_cy(B, F, W.M.metal, Vector3(x0 + k * 1.3, y + 0.02, zz), 0.16, 0.04, Color("#c9ced2"), 12)
		_bx(B, F, W.M.plain, Vector3(x0 + 2.6, y + 0.93, zz), Vector3(5.2, 0.06, 0.02), belt)

## ALBAIK (البيك) – NW pad of the dining block, facing King Abdullah Rd: white pavilion with red bands,
## large red lettering, long queue rails at the entrance (the famous Albaik queue), family entrance.
static func albaik(W, B: MeshBatch, F: Dictionary) -> void:
	placed.append("albaik")
	var red := Color("#d71920")
	var y := 0.16
	var dx := _pad(W, B, F, false)
	var z0 := -23.4
	var z1 := -14.2
	var h := 5.2
	var zb := _body(W, B, F, 7.5, z0, z1, h, Color("#fbfaf7"), 4.0)
	_interior(W, B, F, -7.2, 7.2, zb, z1, {"floor": Color("#e9e4dc"), "wall": Color("#fbf7f2"), "counter": Color("#f4f1ec"), "accent": red, "menu": Color("#fff3ea"), "menu_fg": red, "seat": red,
		"heads": [["وجبات الدجاج", "Chicken meals"], ["الروبيان والسمك", "Shrimp & fish"], ["مشروبات", "Drinks"]]})
	for k in 3:
		_bx(B, F, W.M.plain, Vector3(0, y + h - 0.35 - k * 0.42, (z0 + z1) / 2), Vector3(15.06, 0.2, z1 - z0 + 0.06), red)
	_bx(B, F, W.M.plain, Vector3(0, y + h + 0.15, (z0 + z1) / 2), Vector3(15.4, 0.3, z1 - z0 + 0.4), Color("#ffffff"))
	# raised fascia box over the entrance with the name
	_bx(B, F, _glow(W, Color("#ffffff"), 0.7), Vector3(0, y + h + 0.9, z1 - 0.4), Vector3(8.0, 1.8, 0.9), Color.WHITE)
	_bx(B, F, W.M.plain, Vector3(0, y + h + 0.05, z1 + 0.06), Vector3(8.0, 0.12, 0.02), red)
	_tx(W, F, "البيك", Vector3(-1.9, y + h + 0.95, z1 + 0.07), 1.25, red, W.font_kufi, 3.4)
	_tx(W, F, "ALBAIK", Vector3(2.0, y + h + 0.9, z1 + 0.07), 0.85, red, W.font_ar, 3.6)
	_front(W, B, F, z1, -6.8, 6.8, -3.0, red, Color("#fff4e2"))
	_tx(W, F, "قسم العائلات · Families", Vector3(4.4, y + 3.35, z1 + 0.08), 0.22, red, W.font_ar, 3.0)
	_tx(W, F, "أفراد · Individuals", Vector3(-4.4, y + 3.35, z1 + 0.08), 0.22, red, W.font_ar, 3.0)
	_bx(B, F, W.M.plain, Vector3(0, y + 3.3, z1 + 1.1), Vector3(15.0, 0.14, 2.2), Color("#ffffff"))   # entrance canopy
	_bx(B, F, W.M.plain, Vector3(0, y + 3.2, z1 + 2.2), Vector3(15.0, 0.12, 0.04), red)
	_queue(W, B, F, -2.0, z1 + 0.9, 2, red)
	_roof_kit(W, B, F, 7.5, z0, zb, y + h + 0.3)
	_coll(W, F, -7.5, z0, 7.5, z1, y + h + 1.8)
	var q := CustomerQueue.new()
	q.name = "AlbaikQueue"
	q.F = F
	q.z1 = z1
	q.zb = zb
	q.door_x = -3.0
	W.add_child(q)
	_pylon(W, B, F, -9.4 if dx >= 0 else 9.4, 7.0, Color("#ffffff"), "البيك", "ALBAIK", red, red)

## HERFY (هرفي) – NE pad, facing Olaya St: red pitched roof band over white walls, drive-thru on the side.
static func herfy(W, B: MeshBatch, F: Dictionary) -> void:
	placed.append("herfy")
	var red := Color("#c8102e")
	var y := 0.16
	var dx := _pad(W, B, F, true, 6.0)
	var z0 := -20.0
	var z1 := -12.0
	var h := 4.2
	var hw := 6.0
	var zb := _body(W, B, F, hw, z0, z1, h, Color("#f6efe4"), 4.0)
	_interior(W, B, F, -hw + 0.3, hw - 0.3, zb, z1, {"floor": Color("#d9cbb5"), "wall": Color("#f3e6d3"), "counter": Color("#7a2a1e"), "accent": Color("#ffc20e"), "menu": Color("#c8102e"), "menu_fg": Color("#ffffff"), "seat": Color("#c8102e"),
		"heads": [["برجر", "Burgers"], ["الوجبات", "Meals"], ["آيس كريم", "Ice cream"]]})
	# sloped red roof band (mansard) on all four sides
	for s in [[0.0, z1 + 0.25, hw * 2 + 0.6, 0.0], [0.0, z0 - 0.25, hw * 2 + 0.6, PI], [hw + 0.25, (z0 + z1) / 2, z1 - z0 + 0.6, PI / 2], [-hw - 0.25, (z0 + z1) / 2, z1 - z0 + 0.6, -PI / 2]]:
		var bas := Basis(Vector3.UP, s[3]) * Basis(Vector3.RIGHT, -0.5)
		_bx(B, F, W.M.plain, Vector3(s[0], y + h + 0.6, s[1]), Vector3(s[2], 1.5, 0.12), Color("#a30d24"), bas)
	_bx(B, F, W.M.plain, Vector3(0, y + h + 1.2, (z0 + z1) / 2), Vector3(hw * 2 - 0.6, 0.15, z1 - z0 - 0.8), Color("#8c0b20"))
	_bx(B, F, _glow(W, Color("#ffffff"), 0.7), Vector3(0, y + h + 0.95, z1 + 0.55), Vector3(7.5, 1.6, 0.3), Color.WHITE)
	_tx(W, F, "هرفي", Vector3(-1.7, y + h + 1.0, z1 + 0.72), 1.1, red, W.font_kufi, 3.2)
	_tx(W, F, "HERFY", Vector3(1.9, y + h + 0.95, z1 + 0.72), 0.8, red, W.font_ar, 3.2)
	_front(W, B, F, z1, -hw + 0.4, hw - 0.4, 0.0, red, Color("#fff1dd"))
	_bx(B, F, W.M.plain, Vector3(0, y + 0.35, z1 + 0.05), Vector3(hw * 2, 0.7, 0.1), red)
	_roof_kit(W, B, F, hw - 1.0, z0 + 1.0, zb, y + h + 1.275)
	_coll(W, F, -hw, z0, hw, z1, y + h + 1.5)
	var side := -1.0 if dx > 0.5 else 1.0
	_drive_thru(W, B, F, side, hw, red, Color("#ffc20e"), z0, z1, dx)
	_pylon(W, B, F, -9.4 if dx >= 0 else 9.4, 7.5, red, "هرفي", "HERFY", Color.WHITE, Color("#ffc20e"))

## KUDU (كودو) – SE pad, facing Al-Urubah Rd: modern orange box with vertical fins,
## dark base, terrace seating with parasols, drive-thru.
static func kudu(W, B: MeshBatch, F: Dictionary) -> void:
	placed.append("kudu")
	var orange := Color("#e8600e")
	var brown := Color("#4a2a16")
	var y := 0.16
	var dx := _pad(W, B, F, true, 6.5)
	var z0 := -20.0
	var z1 := -13.0
	var h := 4.8
	var hw := 6.5
	var zb := _body(W, B, F, hw, z0, z1, h, Color("#f4ede3"), 4.0)
	_bx(B, F, W.M.plain, Vector3(0, y + 0.5, (z0 + zb) / 2), Vector3(hw * 2 + 0.02, 1.0, zb - z0 + 0.02), brown)
	for sx in [-1, 1]:
		_bx(B, F, W.M.plain, Vector3(sx * (hw - 0.15), y + 0.5, (zb + z1) / 2), Vector3(0.32, 1.0, z1 - zb), brown)
	_interior(W, B, F, -hw + 0.3, hw - 0.3, zb, z1, {"floor": Color("#6b4a32"), "wall": Color("#f1e4d2"), "counter": Color("#4a2a16"), "accent": orange, "menu": Color("#2b1a10"), "menu_fg": Color("#ffb066"), "seat": orange,
		"heads": [["الساندويتشات", "Sandwiches"], ["الفطور", "Breakfast"], ["المشروبات", "Drinks"]]})
	_bx(B, F, _glow(W, orange, 0.55), Vector3(0, y + h + 0.6, (z0 + z1) / 2), Vector3(hw * 2 + 0.3, 1.2, z1 - z0 + 0.3), Color.WHITE)
	for k in 14:
		_bx(B, F, W.M.plain, Vector3(-hw + 0.45 + k * (hw * 2 - 0.9) / 13.0, y + h / 2 + 0.5, z1 + 0.25), Vector3(0.12, h - 0.4, 0.45), orange)
	_tx(W, F, "كودو", Vector3(-2.2, y + h + 0.62, z1 + 0.17), 1.15, Color.WHITE, W.font_kufi, 3.0)
	_tx(W, F, "KUDU", Vector3(2.2, y + h + 0.6, z1 + 0.17), 0.85, Color.WHITE, W.font_ar, 3.0)
	_front(W, B, F, z1, -hw + 0.3, hw - 0.3, 2.5, brown, Color("#ffe6c4"))
	_roof_kit(W, B, F, hw, z0, zb, y + h + 1.2)
	_coll(W, F, -hw, z0, hw, z1 + 0.5, y + h + 1.3)
	# terrace with parasols in front of the shop (on the apron, clear of the bays)
	for k in 3:
		var tx := -4.2 + k * 2.8
		var tz := z1 + 1.3
		_cy(B, F, W.M.plain, Vector3(tx, y + 0.38, tz), 0.4, 0.04, Color("#e9e2d6"), 14)
		_cy(B, F, W.M.metal, Vector3(tx, y + 0.19, tz), 0.04, 0.38, Color("#5a5f64"), 6)
		_cy(B, F, W.M.metal, Vector3(tx, y + 1.2, tz), 0.03, 2.2, Color("#5a5f64"), 6)
		B.add_mesh(U.cyl(0.02, 1.1, 0.35, 12), W.M.plain, Transform3D(Basis.IDENTITY, F.xf * Vector3(tx, y + 2.25, tz)), orange)
	var side := -1.0 if dx > 0.5 else 1.0
	_drive_thru(W, B, F, side, hw, orange, brown, z0, z1, dx)
	_pylon(W, B, F, -9.4 if dx >= 0 else 9.4, 7.0, orange, "كودو", "KUDU", Color.WHITE, brown)

## MAESTRO PIZZA (مايسترو بيتزا) – SW pad, facing Al-Takhassusi St: black facade, red awning stripe,
## white lettering, red light line, delivery scooters with red top boxes.
static func maestro(W, B: MeshBatch, F: Dictionary) -> void:
	placed.append("maestro")
	var red := Color("#e2231a")
	var black := Color("#1c1c1e")
	var y := 0.16
	var dx := _pad(W, B, F, false)
	var z0 := -21.5
	var z1 := -13.0
	var h := 4.6
	var hw := 5.5
	var zb := _body(W, B, F, hw, z0, z1, h, Color("#3a3a3c"), 3.6)
	_interior(W, B, F, -hw + 0.3, hw - 0.3, zb, z1, {"floor": Color("#2e2e30"), "wall": Color("#d9d4cc"), "counter": Color("#1c1c1e"), "accent": red, "menu": Color("#1c1c1e"), "menu_fg": Color("#ffffff"), "seat": red,
		"heads": [["بيتزا", "Pizza"], ["العروض", "Offers"], ["المقبلات", "Sides"]]})
	_bx(B, F, W.M.plain, Vector3(0, y + h - 0.6, z1 + 0.15), Vector3(hw * 2 + 0.2, 1.4, 0.3), black)
	var neon := _glow(W, red, 2.5)
	_bx(B, F, neon, Vector3(0, y + h - 1.35, z1 + 0.31), Vector3(hw * 2 + 0.2, 0.06, 0.02), Color.WHITE)
	_tx(W, F, "مايسترو بيتزا", Vector3(-2.4, y + h - 0.55, z1 + 0.31), 0.75, Color.WHITE, W.font_ar, 4.8)
	_tx(W, F, "MAESTRO PIZZA", Vector3(2.7, y + h - 0.6, z1 + 0.31), 0.5, red, W.font_ar, 4.6)
	# striped awning
	for k in 11:
		var c := red if k % 2 == 0 else Color("#ffffff")
		_bx(B, F, W.M.plain, Vector3(-hw + 0.5 + k * 1.0, y + 2.95, z1 + 0.75), Vector3(1.0, 0.06, 1.5), c, Basis(Vector3.RIGHT, -0.3))
	_front(W, B, F, z1, -hw + 0.3, hw - 0.3, -2.8, black, Color("#ffe9d2"))
	_roof_kit(W, B, F, hw, z0, zb, y + h)
	_coll(W, F, -hw, z0, hw, z1 + 0.3, y + h + 0.3)
	# delivery scooters with red top boxes, parked beside the shop
	var sx := hw + 1.2 if dx <= 0.5 else -hw - 1.2
	for k in 3:
		var sz := z1 - 1.0 - k * 1.3
		_bx(B, F, W.M.plain, Vector3(sx, y + 0.42, sz), Vector3(1.5, 0.35, 0.35), Color("#e8e8e8"))
		_cy(B, F, W.M.plain, Vector3(sx - 0.6, y + 0.22, sz), 0.22, 0.12, Color("#1d1f21"), 12)
		_cy(B, F, W.M.plain, Vector3(sx + 0.6, y + 0.22, sz), 0.22, 0.12, Color("#1d1f21"), 12)
		_bx(B, F, W.M.plain, Vector3(sx - 0.45, y + 0.95, sz), Vector3(0.5, 0.5, 0.45), red)
		_bx(B, F, W.M.plain, Vector3(sx + 0.65, y + 0.85, sz), Vector3(0.08, 0.7, 0.08), Color("#3a3a3c"))
	_coll(W, F, sx - 0.8, z1 - 3.9, sx + 0.8, z1 - 0.7, y + 1.2)
	_pylon(W, B, F, -9.4 if dx >= 0 else 9.4, 6.5, black, "مايسترو بيتزا", "MAESTRO PIZZA", Color.WHITE, red, W.font_ar)

## SHAWAYAT AL KHALEEJ (شواية الخليج) – grill shop unit in a shop strip: rotisserie window with spit-
## roasted chickens glowing over the coals, extraction hood, its own projecting sign and canopy.
## p = unit centre on the shopfront line, ry = facing.
static func shawaya(W, B: MeshBatch, p: Vector3, ry: float) -> void:
	placed.append("shawayat_al_khaleej")
	var bas := Basis(Vector3.UP, ry)
	var F := {"xf": Transform3D(bas, p), "ang": ry}
	var y := 0.0
	# the real stores' identity (Shwaiat Al-Khalij): a pale aluminium fascia with the Latin name, the round
	# indigo badge and the Arabic name, lit at night; artwork from tools/gen_story_art.py
	var char_col := Color("#2c2385")      # brand indigo (canopy, blade sign)
	var flame := Color("#f07a14")         # the coals
	_bx(B, F, W.M.plain, Vector3(0, 4.55, 0.15), Vector3(7.4, 1.6, 0.25), Color("#d9d9de"))
	var fascia: Texture2D = load("res://assets/story/shawaya_fascia.png")
	_img(W, F, fascia, Vector3(0, 4.55, 0.282), Vector2(7.3, 7.3 * fascia.get_height() / float(fascia.get_width())), 0.0, 0.45)
	var neon := _glow(W, Color("#4b44c8"), 2.0)
	_bx(B, F, neon, Vector3(0, 3.82, 0.29), Vector3(7.4, 0.05, 0.02), Color.WHITE)
	# rotisserie display case projecting from the shopfront (left) and glass door (right)
	var cz := 0.42
	_bx(B, F, W.M.plain, Vector3(-1.2, 0.5, cz), Vector3(4.2, 1.0, 0.84), Color("#6b4a32"))
	_bx(B, F, W.M.stone, Vector3(-1.2, 1.03, cz), Vector3(4.3, 0.06, 0.9), Color("#3a3330"))
	var coals := _glow(W, flame, 2.2)
	_bx(B, F, coals, Vector3(-1.2, 1.1, cz - 0.2), Vector3(3.9, 0.08, 0.3), Color.WHITE)
	var back := _glow(W, Color("#ff9a3c"), 1.0)
	_bx(B, F, back, Vector3(-1.2, 1.95, 0.03), Vector3(4.0, 1.7, 0.04), Color.WHITE)    # glowing heating wall
	for r in 3:
		_bx(B, F, W.M.metal, Vector3(-1.2, 1.4 + r * 0.42, cz), Vector3(4.0, 0.03, 0.03), Color("#c9ced2"))
		for k in 5:
			B.add_mesh(U.sphere(0.15, 10, 6), W.M.plain, Transform3D(bas * Basis.from_scale(Vector3(1.35, 0.9, 1.0)), F.xf * Vector3(-2.8 + k * 0.8, 1.4 + r * 0.42, cz)), Color("#b5651d") if (k + r) % 2 else Color("#9a5218"))
	for x in [-3.3, 0.9]:
		_bx(B, F, W.M.metal, Vector3(x, 1.95, cz + 0.4), Vector3(0.05, 1.8, 0.05), Color("#c9ced2"))
	_bx(B, F, W.M.metal, Vector3(-1.2, 2.88, cz + 0.05), Vector3(4.3, 0.12, 0.95), Color("#a9b0b5"))   # hood
	_bx(B, F, W.M.plain, Vector3(2.3, 1.3, 0.1), Vector3(1.6, 2.6, 0.06), Color("#2a3a45"))
	_bx(B, F, W.M.glass, Vector3(2.3, 1.45, 0.14), Vector3(1.3, 2.1, 0.03), Color("#c4dbe8"))
	# canopy over the shopfront and a projecting blade sign
	_bx(B, F, W.M.plain, Vector3(3.55, 2.7, 1.0), Vector3(0.12, 1.0, 1.2), char_col)
	var badge: Texture2D = load("res://assets/story/shawaya_logo.png")
	for side in [1.0, -1.0]:
		_img(W, F, badge, Vector3(3.55 + side * 0.065, 2.7, 1.0), Vector2(0.86, 0.86), side * PI / 2, 0.5)


## Customers at Al Baik on a continuous loop: they wait in the queue between the rails, go in to the
## counter, come back out and walk round the forecourt to rejoin the end of the line (no teleporting).
class CustomerQueue:
	extends Node3D
	const SPEED := 1.2
	var F: Dictionary
	var z1 := 0.0
	var zb := 0.0
	var door_x := -3.0
	var members: Array = []
	var line: Array = []
	var inside: Array = []
	var timer := 3.0
	var served := 0

	func _ready() -> void:
		if "--noqueue" in OS.get_cmdline_user_args():
			return
		var looks := ["citizen_elder", "citizen_young", "citizen_casual", "citizen_woman", "citizen_elder", "citizen_young"]
		for i in looks.size():
			var r := HumanRig.new(looks[i], looks[i])
			add_child(r)
			var m := {"rig": r, "path": [], "wait": 0.0, "phase": "line", "yaw": 0.0}
			members.append(m)
			line.append(m)
			r.global_position = _w(_slot(i))
			m.yaw = F.ang - PI / 2
			r.rotation.y = m.yaw

	func _w(p: Vector3) -> Vector3:
		return F.xf * p

	func _slot(i: int) -> Vector3:
		return Vector3(-1.6 + i * 0.9, 0.16, z1 + 1.45)

	func _process(dt: float) -> void:
		var pl = Game.player
		var far: bool = pl != null and pl.global_position.distance_to(_w(Vector3(0, 0, z1))) > 90.0
		for m in members:
			m.rig.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
		if far:
			return
		timer -= dt
		if timer <= 0.0 and not line.is_empty() and inside.size() < 2 and line[0].path.is_empty():
			timer = 6.5
			var m: Dictionary = line.pop_front()
			var spot := door_x + inside.size() * 1.2
			m.path = [_w(Vector3(door_x, 0.16, z1 + 1.45)), _w(Vector3(door_x, 0.16, z1 - 0.6)), _w(Vector3(spot, 0.16, zb + 1.9))]
			m.phase = "in"
			m.wait = 5.5
			inside.append(m)
		for i in line.size():
			var m: Dictionary = line[i]
			if m.phase == "line" and m.path.is_empty():
				var t := _w(_slot(i))
				if m.rig.global_position.distance_to(t) > 0.12:
					m.path = [t]
		for m in members:
			_step(m, dt)

	func _step(m: Dictionary, dt: float) -> void:
		var r: HumanRig = m.rig
		var speed := 0.0
		var face: float = m.yaw
		if not m.path.is_empty():
			var t: Vector3 = m.path[0]
			var d := t - r.global_position
			d.y = 0.0
			if d.length() < 0.08:
				m.path.pop_front()
			else:
				speed = SPEED
				r.global_position += d.normalized() * minf(SPEED * dt, d.length())
				face = atan2(d.x, d.z)
		else:
			match m.phase:
				"line":
					face = F.ang - PI / 2
				"in":
					face = F.ang + PI
					m.wait -= dt
					if m.wait <= 0.0:
						m.phase = "out"
						inside.erase(m)
						served += 1
						m.path = [_w(Vector3(door_x, 0.16, z1 - 0.6)), _w(Vector3(door_x - 0.6, 0.16, z1 + 0.8)), _w(Vector3(door_x - 0.6, 0.16, z1 + 3.0)),
							_w(Vector3(4.6, 0.16, z1 + 3.0)), _w(Vector3(4.6, 0.16, z1 + 1.45))]
				"out":
					m.phase = "line"
					line.append(m)
		m.yaw = m.yaw + wrapf(face - m.yaw, -PI, PI) * minf(1.0, dt * 8.0)
		r.rotation.y = m.yaw
		r.set_locomotion(speed, 0.0, 0.0, dt)


## Drive-thru customers: cars arrive along the near lane of the road, turn in at the driveway, cross
## the lot on the far side, go round the back of the building, stop at the menu board to order and
## at the window to collect, then leave by the lot and the driveway, turning right onto the road.
## They keep a gap to the car ahead, and only appear or vanish where the camera can't see.
class DriveThru:
	extends Node3D
	const GAP := 6.0
	const CARS := 3
	var F: Dictionary
	var side := 1.0
	var dx := 0.0
	var lane_x := 8.0
	var menu_z := -20.6
	var window_z := -16.4
	var back_z := -21.8
	var path: Array = []      # local Vector3 points (smoothed), y = 0
	var cum: Array = []       # distance along the path at each point
	var length := 0.0
	var stops: Array = []     # [s, seconds]
	var cars: Array = []
	var served := 0
	var _spawn_cd := 0.0

	func _ready() -> void:
		var lanes_in := -side * 9.45
		var y := 0.0
		var ry := 7.0     # near lane of the road (local +z is out to the road)
		var raw := [
			Vector3(14.0, y, ry), Vector3(dx + 7.0, y, ry), Vector3(dx + 1.6, y, 2.4), Vector3(dx + 1.6, y, -4.2),
			Vector3(lanes_in, y, -4.2), Vector3(lanes_in, y, back_z), Vector3(lane_x, y, back_z),
			Vector3(lane_x, y, -10.0), Vector3(lane_x, y, -4.2 + 0.0), Vector3(dx - 1.6, y, -1.8),
			Vector3(dx - 1.6, y, 2.4), Vector3(dx - 7.0, y, ry), Vector3(-38.0, y, ry)]
		# the exit leg runs along the aisle at -2.0 so it doesn't cross the inbound leg at -4.2
		raw[8] = Vector3(lane_x, y, -2.2)
		raw[9] = Vector3(dx - 1.6, y, -2.2)
		path = _smooth(raw, 3)
		cum = [0.0]
		for i in range(1, path.size()):
			cum.append(cum[-1] + path[i].distance_to(path[i - 1]))
		length = cum[-1]
		# the driver sits ~1 m ahead of the car's centre: line the driver's door up with each stop
		stops = [[_s_near(Vector3(lane_x, y, menu_z - 1.0)), 4.0], [_s_near(Vector3(lane_x, y, window_z - 1.0)), 5.0]]
		if "--noqueue" in OS.get_cmdline_user_args():
			return
		# start with the queue already formed: one at the window, one at the menu, one turning in
		for k in CARS:
			var s0: float = [stops[1][0], stops[0][0], stops[0][0] - GAP - 4.0][k]
			_add_car(s0)

	static func _smooth(pts: Array, it: int) -> Array:
		var p := pts.duplicate()
		for _i in it:
			var q := [p[0]]
			for i in p.size() - 1:
				var a: Vector3 = p[i]
				var b: Vector3 = p[i + 1]
				q.append(a.lerp(b, 0.25))
				q.append(a.lerp(b, 0.75))
			q.append(p[-1])
			p = q
		return p

	func _s_near(lp: Vector3) -> float:
		var best := 0.0
		var bd := INF
		for i in path.size():
			var d: float = path[i].distance_to(lp)
			if d < bd:
				bd = d
				best = cum[i]
		return best

	func _at(s: float) -> Vector3:
		s = clampf(s, 0.0, length)
		var lo := 0
		var hi := cum.size() - 1
		while hi - lo > 1:
			var mid := (lo + hi) / 2
			if cum[mid] <= s:
				lo = mid
			else:
				hi = mid
		var seg: float = cum[hi] - cum[lo]
		var t: float = 0.0 if seg < 0.0001 else (s - cum[lo]) / seg
		return F.xf * path[lo].lerp(path[hi], t)

	func _add_car(s0: float) -> void:
		var tr = Game.world.traffic if Game.world else null
		if tr == null:
			return
		var cols := ["#f4f4f4", "#1b1b1b", "#c9b28a", "#6b6f73", "#2b4a7a", "#e8e4da", "#8c1c1c"]
		var kinds := ["suv", "sedan", "pickup", "hatch", "suv", "van"]
		var n: int = served + cars.size()
		var node: AnimatableBody3D = tr._car_model(Color(cols[(n * 3 + int(side * 2)) % cols.size()]), kinds[n % kinds.size()])
		add_child(node)
		var first := 0
		for st in stops:
			if st[0] < s0 - 0.1:
				first += 1
		var c := {"node": node, "s": s0, "v": 0.0, "stop": first, "wait": 0.0}
		cars.append(c)
		_place(c)

	func _place(c: Dictionary) -> void:
		var p := _at(c.s)
		var ahead := _at(c.s + 1.6)
		var behind := _at(c.s - 1.6)
		var node: AnimatableBody3D = c.node
		node.global_position = Vector3(p.x, 0.02 if c.s < 9.0 or c.s > length - 9.0 else 0.18, p.z)
		var d := ahead - behind
		if d.length() > 0.01:
			node.rotation.y = atan2(d.x, d.z)
		CarModel.spin_wheels(node, c.s - c.get("ps", c.s))
		var tl: StandardMaterial3D = node.get_meta("tail")
		tl.emission_energy_multiplier = 4.0 if c.v < 1.5 else 0.5   # brake lights in the queue
		c.ps = c.s

	func _visible(p: Vector3) -> bool:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return false
		return cam.global_position.distance_to(p) < 120.0 and cam.is_position_in_frustum(p)

	## road obstacles for the city traffic (cars on the road legs)
	func road_obstacles() -> Array:
		var o := []
		for c in cars:
			if c.s < 22.0 or c.s > length - 22.0:
				var p: Vector3 = c.node.global_position
				o.append({"x": p.x, "z": p.z, "ahead": 9.0, "w": 2.4})
		return o

	func _process(dt: float) -> void:
		if cars.is_empty() and _spawn_cd <= 0.0 and "--noqueue" in OS.get_cmdline_user_args():
			return
		var pl = Game.player
		if pl != null and pl.global_position.distance_to(F.xf * Vector3(0, 0, -12)) > 160.0:
			return
		dt = minf(dt, 0.1)
		cars.sort_custom(func(a, b): return a.s > b.s)
		var lead_s := INF
		for c in cars:
			var limit: float = lead_s - GAP
			# next stop ahead of this car
			var stop_s := INF
			if c.stop < stops.size():
				stop_s = stops[c.stop][0]
			var target := minf(limit, stop_s)
			var vmax := 7.0 if (c.s < 14.0 or c.s > length - 14.0) else 3.2
			if c.wait > 0.0:
				c.wait -= dt
				c.v = 0.0
				if c.wait <= 0.0:
					c.stop += 1
					if c.stop == 2:
						served += 1
			else:
				var gap: float = target - c.s
				# brake to stop exactly at the target (v^2 = 2 a d), 2.5 m/s^2
				var vt := clampf(sqrt(maxf(gap, 0.0) * 5.0), 0.0, vmax)
				c.v = move_toward(c.v, vt, dt * (2.5 if vt > c.v else 6.0))
				c.s += c.v * dt
				if c.stop < stops.size() and c.s >= stop_s - 0.06 and stop_s <= limit + 0.01:
					c.s = stop_s
					c.wait = stops[c.stop][1]
			_place(c)
			lead_s = c.s
		# leave at the end of the road leg once out of sight
		for c in cars.duplicate():
			if c.s >= length - 0.05 and not _visible(c.node.global_position):
				c.node.queue_free()
				cars.erase(c)
				_spawn_cd = 2.0
		_spawn_cd -= dt
		var waiting := 0
		for c in cars:
			if c.stop < 2:
				waiting += 1
		if waiting < CARS and cars.size() < 6 and _spawn_cd <= 0.0:
			var last_s := INF
			for c in cars:
				last_s = minf(last_s, c.s)
			if last_s > GAP + 2.0 and not _visible(_at(0.0)):
				_add_car(0.0)
				_spawn_cd = 2.5
