class_name ProceduralF15Visuals
extends Node3D

# Costruisce un modello 3D procedurale dell'F-15 Eagle usando solo MeshInstance3D
# (zero CSG per prestazioni elevate) con tutti i nodi pivot standard di plane.gd:
# LeftAileron, RightAileron, LeftFlap, RightFlap, Elevator, LeftRudder, RightRudder,
# Afterburner0..1, Wheel0..2, WheelSpin0..2, WheelSmoke0..2, WingtipTrail0..1, ContactPoints.

var _built: bool = false

func _make_mat(col: Color, rough: float = 0.45, metal: float = 0.15, transp: bool = false, emissive: Color = Color.BLACK, emissive_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if transp:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive_energy > 0.0:
		m.emission_enabled = true
		m.emission = emissive
		m.emission_energy_multiplier = emissive_energy
	return m

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, top_rad: float, bot_rad: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, radial_segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_rad
	mesh.bottom_radius = bot_rad
	mesh.height = h
	mesh.radial_segments = radial_segs
	mesh.rings = 1
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_sphere(parent: Node3D, rad: float, scale_vec: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = rad
	mesh.height = rad * 2.0
	mesh.radial_segments = 16
	mesh.rings = 10
	mesh.material = mat
	mi.mesh = mesh
	mi.scale = scale_vec
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

# Aggiunge un quadrilatero a SurfaceTool orientando automaticamente il winding verso outward_hint
func _st_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward_hint: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.dot(outward_hint) >= 0.0:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(d)
	else:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)

# Crea un pannello alare trapezoidale a freccia (ala, stabilatore o deriva) con normali pulite
func _add_swept_wing_panel(
	parent: Node3D,
	root_x: float, tip_x: float,
	root_le_z: float, root_te_z: float,
	tip_le_z: float, tip_te_z: float,
	y_root: float, y_tip: float,
	thick_root: float, thick_tip: float,
	mat: Material
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var r_ht: float = thick_root * 0.5
	var t_ht: float = thick_tip * 0.5

	var r_le_t := Vector3(root_x, y_root + r_ht * 0.7, root_le_z)
	var r_le_b := Vector3(root_x, y_root - r_ht * 0.7, root_le_z)
	var r_te_t := Vector3(root_x, y_root + r_ht * 0.45, root_te_z)
	var r_te_b := Vector3(root_x, y_root - r_ht * 0.45, root_te_z)

	var t_le_t := Vector3(tip_x, y_tip + t_ht * 0.7, tip_le_z)
	var t_le_b := Vector3(tip_x, y_tip - t_ht * 0.7, tip_le_z)
	var t_te_t := Vector3(tip_x, y_tip + t_ht * 0.45, tip_te_z)
	var t_te_b := Vector3(tip_x, y_tip - t_ht * 0.45, tip_te_z)

	var out_x := Vector3(sign(tip_x - root_x), 0.0, 0.0)
	_st_quad(st, r_le_t, t_le_t, t_te_t, r_te_t, Vector3.UP)
	_st_quad(st, r_le_b, r_te_b, t_te_b, t_le_b, Vector3.DOWN)
	_st_quad(st, r_le_t, r_le_b, t_le_b, t_le_t, Vector3(0.0, 0.0, 1.0))
	_st_quad(st, r_te_t, t_te_t, t_te_b, r_te_b, Vector3(0.0, 0.0, -1.0))
	_st_quad(st, t_le_t, t_le_b, t_te_b, t_te_t, out_x)
	_st_quad(st, r_le_t, r_te_t, r_te_b, r_le_b, -out_x)

	st.generate_normals()
	var arr_mesh := st.commit()
	arr_mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.mesh = arr_mesh
	parent.add_child(mi)
	return mi

# Crea una deriva verticale trapezoidale a freccia centrata su x_pos
func _add_swept_fin(
	parent: Node3D,
	x_pos: float,
	y_bot: float, y_top: float,
	bot_le_z: float, bot_te_z: float,
	top_le_z: float, top_te_z: float,
	thick: float,
	mat: Material
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ht: float = thick * 0.5

	var b_le_l := Vector3(x_pos + ht, y_bot, bot_le_z)
	var b_le_r := Vector3(x_pos - ht, y_bot, bot_le_z)
	var b_te_l := Vector3(x_pos + ht * 0.7, y_bot, bot_te_z)
	var b_te_r := Vector3(x_pos - ht * 0.7, y_bot, bot_te_z)

	var t_le_l := Vector3(x_pos + ht * 0.7, y_top, top_le_z)
	var t_le_r := Vector3(x_pos - ht * 0.7, y_top, top_le_z)
	var t_te_l := Vector3(x_pos + ht * 0.5, y_top, top_te_z)
	var t_te_r := Vector3(x_pos - ht * 0.5, y_top, top_te_z)

	_st_quad(st, b_le_l, t_le_l, t_te_l, b_te_l, Vector3.RIGHT)
	_st_quad(st, b_le_r, b_te_r, t_te_r, t_le_r, Vector3.LEFT)
	_st_quad(st, b_le_l, b_le_r, t_le_r, t_le_l, Vector3(0.0, 0.0, 1.0))
	_st_quad(st, b_te_l, t_te_l, t_te_r, b_te_r, Vector3(0.0, 0.0, -1.0))
	_st_quad(st, t_le_l, t_le_r, t_te_r, t_te_l, Vector3.UP)
	_st_quad(st, b_le_l, b_te_l, b_te_r, b_le_r, Vector3.DOWN)

	st.generate_normals()
	var arr_mesh := st.commit()
	arr_mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.mesh = arr_mesh
	parent.add_child(mi)
	return mi

func build(stats: PlaneData, wheel_positions: Array[Vector3]) -> void:
	if _built:
		return
	_built = true
	name = "F15Visuals"

	# Palette Air Superiority "Compass Ghost Grey"
	var mat_body := _make_mat(Color(0.60, 0.64, 0.69), 0.42, 0.22)
	var mat_accent := _make_mat(Color(0.43, 0.47, 0.52), 0.46, 0.20)
	var mat_radome := _make_mat(Color(0.24, 0.27, 0.31), 0.50, 0.10)
	var mat_titanium := _make_mat(Color(0.32, 0.31, 0.35), 0.32, 0.72)
	var mat_dark := _make_mat(Color(0.11, 0.12, 0.14), 0.55, 0.25)
	var mat_canopy := _make_mat(Color(0.22, 0.32, 0.40, 0.62), 0.10, 0.45, true)
	var mat_tire := _make_mat(Color(0.11, 0.11, 0.12), 0.88, 0.0)
	var mat_rim := _make_mat(Color(0.75, 0.77, 0.80), 0.30, 0.55)
	var mat_ab_outer := _make_mat(Color(1.0, 0.52, 0.12, 0.72), 0.2, 0.0, true, Color(1.0, 0.45, 0.08), 3.2)
	var mat_ab_inner := _make_mat(Color(0.85, 0.94, 1.0, 0.85), 0.1, 0.0, true, Color(0.65, 0.85, 1.0), 4.5)

	var tail_z: float = -stats.tail_distance
	var half_span: float = stats.wing_span * 0.5

	# =========================================================================
	# 1. FUSOLIERA, MUSO RADOME, CABINA A BOLLA E PRESE D'ARIA GEMELLE
	# =========================================================================
	# Muso affusolato (Radome)
	_add_cyl(self, 0.04, 0.48, 2.35, Vector3(0.0, 0.0, 7.25), mat_radome, Vector3(90.0, 0.0, 0.0))
	_add_cyl(self, 0.48, 0.62, 1.65, Vector3(0.0, 0.04, 5.25), mat_body, Vector3(90.0, 0.0, 0.0))

	# Fusoliera anteriore cabina + dorso
	_add_box(self, Vector3(1.12, 0.92, 3.4), Vector3(0.0, 0.04, 3.65), mat_body)
	_add_box(self, Vector3(0.96, 0.34, 4.4), Vector3(0.0, 0.52, 0.4), mat_accent) # Dorsale dietro cabina

	# Canopy a bolla stile F-15 + montante anteriore
	_add_sphere(self, 0.56, Vector3(0.82, 0.76, 2.85), Vector3(0.0, 0.58, 4.15), mat_canopy)
	_add_box(self, Vector3(0.76, 0.08, 0.12), Vector3(0.0, 0.72, 4.85), mat_dark)

	# Corpo centrale largo bimotore + ponte posteriore in titanio
	_add_box(self, Vector3(2.38, 0.78, 6.2), Vector3(0.0, 0.05, -0.65), mat_body)
	_add_box(self, Vector3(2.10, 0.72, 2.7), Vector3(0.0, 0.06, -4.65), mat_titanium)
	# Trave centrale tra i due motori ("stinger" posteriore)
	_add_box(self, Vector3(0.36, 0.38, 2.1), Vector3(0.0, 0.06, tail_z - 0.1), mat_titanium)

	# Prese d'aria rettangolari inclinate laterali (iconiche dell'F-15)
	for side in [1.0, -1.0]:
		_add_box(self, Vector3(0.78, 0.86, 4.2), Vector3(side * 1.02, 0.06, 1.85), mat_body)
		_add_box(self, Vector3(0.78, 0.10, 0.95), Vector3(side * 1.02, 0.48, 3.85), mat_accent, Vector3(12.0, 0.0, 0.0))
		_add_box(self, Vector3(0.64, 0.70, 0.18), Vector3(side * 1.02, 0.04, 3.92), mat_dark) # Bocca presa d'aria

		# Carene laterali dei motori (booms posteriori)
		_add_cyl(self, 0.46, 0.44, 3.4, Vector3(side * 0.64, 0.04, -4.55), mat_titanium, Vector3(90.0, 0.0, 0.0))
		# Ugello di scarico "turkey feathers"
		_add_cyl(self, 0.43, 0.36, 0.72, Vector3(side * 0.64, 0.04, -6.55), mat_dark, Vector3(90.0, 0.0, 0.0))

	# =========================================================================
	# 2. FIAMME POSTBRUCIATORI (Afterburner0 / Afterburner1)
	# =========================================================================
	for idx in range(2):
		var side: float = 1.0 if idx == 0 else -1.0
		var ab_root := Node3D.new()
		ab_root.name = "Afterburner%d" % idx
		ab_root.position = Vector3(side * 0.64, 0.04, -6.88)
		ab_root.visible = false
		add_child(ab_root)
		# Cono esterno arancio-ambra rivolto verso -Z
		_add_cyl(ab_root, 0.30, 0.02, 2.6, Vector3(0.0, 0.0, -1.3), mat_ab_outer, Vector3(90.0, 0.0, 0.0), 12)
		# Nucleo interno bianco-azzurro
		_add_cyl(ab_root, 0.18, 0.02, 1.5, Vector3(0.0, 0.0, -0.75), mat_ab_inner, Vector3(90.0, 0.0, 0.0), 10)

	# =========================================================================
	# 3. ALI A FRECCIA TRAPEZOIDALI + FLAP + ALETTONI + SCIE PUNTA ALARE
	# =========================================================================
	var wing_y: float = stats.wing_height + 0.25
	var root_x_abs: float = 1.15
	var tip_x_abs: float = max(3.5, half_span)
	var root_le_z: float = 2.35
	var root_te_z: float = -2.35
	var tip_le_z: float = -0.85
	var tip_te_z: float = -2.45
	var tip_y: float = wing_y + (tip_x_abs - root_x_abs) * tan(deg_to_rad(stats.dihedral_deg))

	var trail_mesh := SphereMesh.new()
	trail_mesh.radius = 0.14
	trail_mesh.height = 0.28
	trail_mesh.material = _make_mat(Color(0.95, 0.97, 1.0, 0.45), 0.6, 0.0, true)

	var trail_idx: int = 0
	for side in [1.0, -1.0]:
		var is_left: bool = (side > 0.0)
		_add_swept_wing_panel(
			self,
			side * root_x_abs, side * tip_x_abs,
			root_le_z, root_te_z,
			tip_le_z, tip_te_z,
			wing_y, tip_y,
			0.22, 0.09,
			mat_body
		)

		# Flap interno incernierato sul bordo d'uscita
		var flap_span: float = (tip_x_abs - root_x_abs) * 0.42
		var flap_piv := Node3D.new()
		flap_piv.name = "LeftFlap" if is_left else "RightFlap"
		flap_piv.position = Vector3(side * (root_x_abs + flap_span * 0.5 + 0.08), wing_y, root_te_z)
		add_child(flap_piv)
		_add_box(flap_piv, Vector3(flap_span, 0.08, 0.55), Vector3(0.0, 0.0, -0.27), mat_accent)

		# Alettone esterno incernierato
		var ail_span: float = (tip_x_abs - root_x_abs) * 0.44
		var ail_piv := Node3D.new()
		ail_piv.name = "LeftAileron" if is_left else "RightAileron"
		ail_piv.position = Vector3(side * (root_x_abs + flap_span + ail_span * 0.5 + 0.14), lerp(wing_y, tip_y, 0.72), -2.40)
		add_child(ail_piv)
		_add_box(ail_piv, Vector3(ail_span, 0.07, 0.48), Vector3(0.0, 0.0, -0.24), mat_accent)

		# Scie di condensazione alle punte alari
		var trail := CPUParticles3D.new()
		trail.name = "WingtipTrail%d" % trail_idx
		trail_idx += 1
		trail.position = Vector3(side * tip_x_abs, tip_y, tip_te_z)
		trail.emitting = false
		trail.amount = 40
		trail.lifetime = 0.55
		trail.local_coords = false
		trail.mesh = trail_mesh
		trail.direction = Vector3(0.0, 0.0, -1.0)
		trail.spread = 3.0
		trail.initial_velocity_min = 0.2
		trail.initial_velocity_max = 0.8
		trail.gravity = Vector3.ZERO
		trail.scale_amount_min = 0.4
		trail.scale_amount_max = 0.9
		add_child(trail)

	# =========================================================================
	# 4. DOPPIA DERIVA VERTICALE + TIMONI (LeftRudder / RightRudder) + STABILATORI
	# =========================================================================
	for side in [1.0, -1.0]:
		var is_left: bool = (side > 0.0)
		var fin_x: float = side * 1.18
		_add_swept_fin(
			self, fin_x,
			0.40, 2.85,
			-3.25, -5.55,
			-4.95, -5.95,
			0.13,
			mat_body
		)
		# Pod elettronico in cima alla deriva (dettaglio tipico F-15)
		_add_cyl(self, 0.06, 0.06, 1.05, Vector3(fin_x, 2.88, -5.45), mat_accent, Vector3(90.0, 0.0, 0.0), 8)

		var rudder_piv := Node3D.new()
		rudder_piv.name = "LeftRudder" if is_left else "RightRudder"
		rudder_piv.position = Vector3(fin_x, 1.48, -5.70)
		add_child(rudder_piv)
		_add_box(rudder_piv, Vector3(0.08, 1.85, 0.45), Vector3(0.0, 0.0, -0.22), mat_accent)

	# Stabilatori orizzontali mobili a freccia (Elevator)
	var elev_piv := Node3D.new()
	elev_piv.name = "Elevator"
	elev_piv.position = Vector3(0.0, 0.06, tail_z)
	add_child(elev_piv)
	for side in [1.0, -1.0]:
		_add_swept_wing_panel(
			elev_piv,
			side * 1.12, side * 3.55,
			0.85, -1.05,
			-0.45, -1.25,
			0.0, -0.05,
			0.11, 0.06,
			mat_accent
		)

	# =========================================================================
	# 5. CARRELLO TRICICLO (Wheel0..2, WheelSpin0..2, WheelSmoke0..2)
	# =========================================================================
	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.24
	puff_mesh.height = 0.48
	puff_mesh.material = _make_mat(Color(0.92, 0.92, 0.92, 0.55), 0.8, 0.0, true)

	for i in range(wheel_positions.size()):
		var is_aux: bool = (i == 2)
		var w_pos: Vector3 = wheel_positions[i]
		var w_rad: float = 0.24 if is_aux else 0.36
		var w_thick: float = 0.16 if is_aux else 0.26

		var w_holder := Node3D.new()
		w_holder.name = "Wheel%d" % i
		w_holder.position = w_pos + Vector3(0.0, w_rad, 0.0)
		add_child(w_holder)

		# Gamba oleopneumatica verticale
		var strut_h: float = abs(w_pos.y) - w_rad + 0.15
		_add_cyl(w_holder, 0.07, 0.06, strut_h, Vector3(0.0, strut_h * 0.5, 0.0), mat_rim, Vector3.ZERO, 10)
		if not is_aux:
			var side_sign: float = sign(w_pos.x)
			_add_box(w_holder, Vector3(0.06, 0.55, 0.09), Vector3(-side_sign * 0.22, strut_h * 0.65, 0.0), mat_titanium, Vector3(0.0, 0.0, side_sign * 28.0))

		var spin_node := Node3D.new()
		spin_node.name = "WheelSpin%d" % i
		w_holder.add_child(spin_node)
		_add_cyl(spin_node, w_rad, w_rad, w_thick, Vector3.ZERO, mat_tire, Vector3(0.0, 0.0, 90.0), 14)
		_add_cyl(spin_node, w_rad * 0.52, w_rad * 0.52, w_thick + 0.02, Vector3.ZERO, mat_rim, Vector3(0.0, 0.0, 90.0), 12)

		var smoke := CPUParticles3D.new()
		smoke.name = "WheelSmoke%d" % i
		smoke.position = Vector3(0.0, -w_rad * 0.8, -0.1)
		smoke.emitting = false
		smoke.amount = 24
		smoke.lifetime = 0.55
		smoke.local_coords = false
		smoke.mesh = puff_mesh
		smoke.direction = Vector3(0.0, 0.35, -1.0)
		smoke.spread = 28.0
		smoke.initial_velocity_min = 1.5
		smoke.initial_velocity_max = 4.5
		smoke.gravity = Vector3(0.0, 1.2, 0.0)
		smoke.scale_amount_min = 0.6
		smoke.scale_amount_max = 1.5
		w_holder.add_child(smoke)

	# =========================================================================
	# 6. PUNTI DI CONTATTO STRUTTURALI (ContactPoints)
	# =========================================================================
	var contacts := Node3D.new()
	contacts.name = "ContactPoints"
	add_child(contacts)
	var pts: Array[Vector3] = [
		Vector3(0.0, -0.35, 8.2),           # Punta muso
		Vector3(0.0, -0.40, -6.7),          # Ugelli posteriori
		Vector3(tip_x_abs, tip_y, tip_te_z), # Punta ala sinistra
		Vector3(-tip_x_abs, tip_y, tip_te_z) # Punta ala destra
	]
	for p in pts:
		var m := Marker3D.new()
		m.position = p
		contacts.add_child(m)
