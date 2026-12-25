class_name ProceduralPiperVisuals
extends Node3D

# Costruisce il modello 3D Cozy stile Piper J-3 Cub con nomi nodo standard
# compatibili con plane.gd (PropellerPivot, LeftAileron, RightAileron, LeftFlap,
# RightFlap, Elevator, Rudder, Wheel0..2, WheelSpin0..2, WheelSmoke0..2, WingtipTrail0..1).

var prop_blur_mat: StandardMaterial3D = null

func _make_mat(col: Color, rough: float = 0.45, metal: float = 0.05, transp: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if transp:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.size = sz
	b.position = pos
	b.rotation_degrees = rot_deg
	b.material = mat
	parent.add_child(b)
	return b

func _add_cyl(parent: Node3D, rad: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, cone: bool = false) -> CSGCylinder3D:
	var c := CSGCylinder3D.new()
	c.radius = rad
	c.height = h
	c.cone = cone
	c.position = pos
	c.rotation_degrees = rot_deg
	c.material = mat
	parent.add_child(c)
	return c

func build(stats: PlaneData, wheel_positions: Array[Vector3]) -> void:
	name = "AircraftVisuals"

	var mat_yellow := _make_mat(Color(0.96, 0.76, 0.12), 0.42, 0.05)
	var mat_control := _make_mat(Color(0.92, 0.48, 0.10), 0.45, 0.05) # Arancio caldo per superfici mobili
	var mat_dark := _make_mat(Color(0.15, 0.16, 0.18), 0.5, 0.15)
	var mat_metal := _make_mat(Color(0.32, 0.34, 0.38), 0.35, 0.65)
	var mat_glass := _make_mat(Color(0.20, 0.34, 0.46, 0.22), 0.10, 0.35, true)
	var mat_tire := _make_mat(Color(0.12, 0.12, 0.13), 0.85, 0.0)

	# 1. FUSOLIERA (CABINA CAVA PER COCKPIT 1P), VETRATE CON MONTANTI E MOTORE BOXER
	# Guscio esterno cabina cavo (z: -0.10 .. +2.90, x: ±0.575, y: -0.575 .. +0.475)
	_add_box(self, Vector3(1.15, 0.24, 3.0), Vector3(0.0, -0.455, 1.4), mat_yellow)     # Pavimento/pancia
	_add_box(self, Vector3(0.08, 0.82, 3.0), Vector3(0.535, 0.06, 1.4), mat_yellow)     # Fiancata sinistra
	_add_box(self, Vector3(0.08, 0.82, 3.0), Vector3(-0.535, 0.06, 1.4), mat_yellow)    # Fiancata destra
	_add_box(self, Vector3(1.06, 0.84, 0.18), Vector3(0.0, 0.05, -0.01), mat_yellow)    # Paratia posteriore
	_add_box(self, Vector3(1.12, 0.82, 0.62), Vector3(0.0, -0.02, 2.59), mat_yellow)    # Paratia anteriore/cofano

	_add_box(self, Vector3(0.95, 0.82, 1.5), Vector3(0.0, -0.10, 3.55), mat_yellow) # Cofano motore anteriore
	_add_box(self, Vector3(0.75, 0.45, 0.45), Vector3(0.0, -0.10, 4.35), mat_dark)  # Griglia frontale motore
	if stats.has_engine:
		# Cilindri motore Boxer contrapposti (tipici del Piper J-3 Cub)
		_add_box(self, Vector3(1.55, 0.28, 0.55), Vector3(0.0, -0.12, 3.85), mat_metal)

	# Vetrate cabina sottili + montanti tubolari ("Greenhouse" visibile da fuori e trasparente da dentro)
	_add_mesh_box(self, Vector3(1.04, 0.62, 0.02), Vector3(0.0, 0.64, 2.28), mat_glass, Vector3(36.0, 0.0, 0.0)) # Parabrezza
	for side in [-1.0, 1.0]:
		_add_mesh_box(self, Vector3(0.02, 0.44, 1.88), Vector3(side * 0.53, 0.66, 1.15), mat_glass) # Vetro laterale
		# Montanti A (parabrezza), B (centrale) e C (posteriore)
		_add_mesh_box(self, Vector3(0.04, 0.62, 0.04), Vector3(side * 0.52, 0.64, 2.28), mat_dark, Vector3(36.0, 0.0, 0.0))
		_add_mesh_box(self, Vector3(0.04, 0.46, 0.04), Vector3(side * 0.52, 0.66, 1.38), mat_dark)
		_add_mesh_box(self, Vector3(0.04, 0.50, 0.04), Vector3(side * 0.52, 0.64, 0.26), mat_dark, Vector3(-18.0, 0.0, 0.0))
		_add_mesh_box(self, Vector3(0.04, 0.04, 1.92), Vector3(side * 0.52, 0.87, 1.14), mat_dark) # Longherone tetto
	_add_mesh_box(self, Vector3(1.06, 0.04, 0.04), Vector3(0.0, 0.87, 2.08), mat_dark) # Traversa superiore parabrezza
	_add_mesh_box(self, Vector3(1.04, 0.46, 0.02), Vector3(0.0, 0.64, 0.22), mat_glass, Vector3(-18.0, 0.0, 0.0)) # Lunotto post.

	# Cono di coda rastremato + Strisce lampo nere Piper sui due fianchi esterni
	var tail_z: float = -stats.tail_distance
	var rear_len: float = abs(tail_z) + 0.3
	_add_box(self, Vector3(0.82, 0.78, rear_len * 0.55), Vector3(0.0, -0.02, -1.3), mat_yellow)
	_add_box(self, Vector3(0.48, 0.56, rear_len * 0.55), Vector3(0.0, 0.04, tail_z * 0.68), mat_yellow)
	_add_mesh_box(self, Vector3(0.02, 0.14, 4.2), Vector3(0.585, -0.05, 0.6), mat_dark)
	_add_mesh_box(self, Vector3(0.02, 0.14, 4.2), Vector3(-0.585, -0.05, 0.6), mat_dark)

	# 1b. INTERNO COCKPIT COZY PIPER (Cruscotto in legno, strumenti 3D, cloche, manetta, sedile)
	_build_cockpit(mat_dark, mat_metal)

	# 2. ELICA ANTERIORE ANIMATA + DISCO DI MOTION BLUR (solo se l'aereo ha un motore)
	if stats.has_engine:
		var propeller_pivot := Node3D.new()
		propeller_pivot.name = "PropellerPivot"
		propeller_pivot.position = Vector3(0.0, -0.10, 4.62)
		add_child(propeller_pivot)
		_add_cyl(propeller_pivot, 0.20, 0.38, Vector3(0.0, 0.0, 0.12), mat_metal, Vector3(90.0, 0.0, 0.0), true) # Ogiva
		_add_box(propeller_pivot, Vector3(0.16, 2.05, 0.04), Vector3.ZERO, mat_dark, Vector3(0.0, 8.0, 0.0))       # Pale elica
		_add_box(propeller_pivot, Vector3(0.16, 0.18, 0.045), Vector3(0.0, 0.94, 0.0), mat_yellow)                 # Punta gialla sup
		_add_box(propeller_pivot, Vector3(0.16, 0.18, 0.045), Vector3(0.0, -0.94, 0.0), mat_yellow)                # Punta gialla inf
		prop_blur_mat = _make_mat(Color(0.85, 0.88, 0.92, 0.0), 0.2, 0.1, true)
		_add_cyl(propeller_pivot, 1.02, 0.02, Vector3(0.0, 0.0, 0.02), prop_blur_mat, Vector3(90.0, 0.0, 0.0))

	# 3. ALI ALTE CON DIEDRO REALE + MONTANTI A "V" + FLAP E ALETTONI INCERNIERATI
	var wing_y: float = stats.wing_height + 0.42
	var wing_z: float = 1.35
	var half_span: float = stats.wing_span * 0.5
	var chord: float = 1.45
	_add_box(self, Vector3(1.25, 0.16, chord), Vector3(0.0, wing_y, wing_z), mat_yellow) # Radice centrale sopra cabina

	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.16
	smoke_mesh.height = 0.32
	var trail_mat := _make_mat(Color(0.95, 0.97, 1.0, 0.42), 0.6, 0.0, true)
	smoke_mesh.material = trail_mat

	var trail_idx: int = 0
	for side in [1.0, -1.0]: # +1.0 = Ala Sinistra (+X), -1.0 = Ala Destra (-X)
		var is_left: bool = (side > 0.0)
		var w_piv := Node3D.new()
		w_piv.position = Vector3(side * 0.55, wing_y, wing_z)
		w_piv.rotation_degrees = Vector3(0.0, 0.0, side * stats.dihedral_deg)
		add_child(w_piv)

		var panel_len: float = max(2.0, half_span - 0.55)
		_add_box(w_piv, Vector3(panel_len, 0.14, chord * 0.72), Vector3(side * panel_len * 0.5, 0.0, chord * 0.14), mat_yellow)
		_add_box(w_piv, Vector3(0.35, 0.15, chord * 0.72), Vector3(side * (panel_len - 0.25), 0.0, chord * 0.14), mat_dark)

		# FLAP INTERNO
		var flap_piv := Node3D.new()
		flap_piv.name = "LeftFlap" if is_left else "RightFlap"
		var flap_len: float = panel_len * 0.46
		flap_piv.position = Vector3(side * (flap_len * 0.5 + 0.05), 0.0, -chord * 0.22)
		w_piv.add_child(flap_piv)
		_add_box(flap_piv, Vector3(flap_len, 0.10, chord * 0.32), Vector3(0.0, 0.0, -chord * 0.16), mat_control)

		# ALETTONE ESTERNO
		var ail_piv := Node3D.new()
		ail_piv.name = "LeftAileron" if is_left else "RightAileron"
		var ail_len: float = panel_len * 0.48
		ail_piv.position = Vector3(side * (flap_len + ail_len * 0.5 + 0.10), 0.0, -chord * 0.22)
		w_piv.add_child(ail_piv)
		_add_box(ail_piv, Vector3(ail_len, 0.10, chord * 0.32), Vector3(0.0, 0.0, -chord * 0.16), mat_control)

		# Montanti alari obliqui stile Piper
		var strut_len: float = panel_len * 0.58
		_add_box(w_piv, Vector3(strut_len, 0.05, 0.08), Vector3(side * strut_len * 0.48, -0.58, 0.15), mat_metal, Vector3(0.0, 0.0, side * 24.0))

		# Scia di condensazione sulla punta alare (Wingtip Vortex Trail)
		var trail := CPUParticles3D.new()
		trail.name = "WingtipTrail%d" % trail_idx
		trail_idx += 1
		trail.position = Vector3(side * panel_len, 0.0, -chord * 0.3)
		trail.emitting = false
		trail.amount = 36
		trail.lifetime = 0.65
		trail.local_coords = false
		trail.mesh = smoke_mesh
		trail.direction = Vector3(0.0, 0.0, -1.0)
		trail.spread = 4.0
		trail.initial_velocity_min = 0.2
		trail.initial_velocity_max = 0.8
		trail.gravity = Vector3.ZERO
		trail.scale_amount_min = 0.45
		trail.scale_amount_max = 0.85
		w_piv.add_child(trail)

	# 4. IMPENNAGGIO DI CODA CON EQUILIBRATORE E TIMONE INCERNIERATI
	_add_box(self, Vector3(3.1, 0.10, 0.55), Vector3(0.0, 0.15, tail_z + 0.35), mat_yellow)
	var elevator_pivot := Node3D.new()
	elevator_pivot.name = "Elevator"
	elevator_pivot.position = Vector3(0.0, 0.15, tail_z + 0.08)
	add_child(elevator_pivot)
	_add_box(elevator_pivot, Vector3(3.1, 0.09, 0.45), Vector3(0.0, 0.0, -0.22), mat_control)

	_add_box(self, Vector3(0.11, 1.25, 0.68), Vector3(0.0, 0.68, tail_z + 0.38), mat_yellow, Vector3(-14.0, 0.0, 0.0))
	var rudder_pivot := Node3D.new()
	rudder_pivot.name = "Rudder"
	rudder_pivot.position = Vector3(0.0, 0.65, tail_z + 0.04)
	add_child(rudder_pivot)
	_add_box(rudder_pivot, Vector3(0.09, 1.25, 0.48), Vector3(0.0, 0.0, -0.24), mat_control)

	# 5. CARRELLO D'ATTERRAGGIO CON GAMBE, CERCHIONI GIALLI ROTANTI E FUMO GOMME
	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.24
	puff_mesh.height = 0.48
	var puff_mat := _make_mat(Color(0.92, 0.92, 0.92, 0.55), 0.8, 0.0, true)
	puff_mesh.material = puff_mat

	for i in range(wheel_positions.size()):
		var is_aux: bool = (i == 2)
		var w_pos: Vector3 = wheel_positions[i]
		var w_rad: float = 0.22 if is_aux else 0.36
		var w_thick: float = 0.14 if is_aux else 0.22

		var w_holder := Node3D.new()
		w_holder.name = "Wheel%d" % i
		w_holder.position = w_pos + Vector3(0.0, w_rad, 0.0)
		add_child(w_holder)

		if not is_aux:
			var side_sign: float = sign(w_pos.x)
			_add_box(w_holder, Vector3(0.07, 0.95, 0.12), Vector3(-side_sign * 0.42, 0.42, 0.0), mat_metal, Vector3(0.0, 0.0, side_sign * 32.0))
		else:
			_add_box(w_holder, Vector3(0.05, 0.45, 0.08), Vector3(0.0, 0.22, 0.08), mat_metal, Vector3(-25.0, 0.0, 0.0))

		var spin_node := Node3D.new()
		spin_node.name = "WheelSpin%d" % i
		w_holder.add_child(spin_node)
		_add_cyl(spin_node, w_rad, w_thick, Vector3.ZERO, mat_tire, Vector3(0.0, 0.0, 90.0))
		_add_cyl(spin_node, w_rad * 0.52, w_thick + 0.02, Vector3.ZERO, mat_yellow, Vector3(0.0, 0.0, 90.0))
		_add_box(spin_node, Vector3(w_thick + 0.04, w_rad * 1.5, 0.06), Vector3.ZERO, mat_dark)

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
		smoke.initial_velocity_max = 4.0
		smoke.gravity = Vector3(0.0, 1.2, 0.0)
		smoke.scale_amount_min = 0.6
		smoke.scale_amount_max = 1.4
		w_holder.add_child(smoke)

func _add_mesh_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_mesh_cyl(parent: Node3D, rad: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = rad
	mesh.bottom_radius = rad
	mesh.height = h
	mesh.radial_segments = segs
	mesh.rings = 1
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_cockpit_gauge(parent: Node3D, pos: Vector3, rad: float, mat_bezel: Material, mat_face: Material, mat_needle: Material, needle_name: String) -> void:
	_add_mesh_cyl(parent, rad + 0.008, 0.014, pos, mat_bezel, Vector3(90.0, 0.0, 0.0), 16)
	_add_mesh_cyl(parent, rad, 0.016, pos + Vector3(0.0, 0.0, -0.003), mat_face, Vector3(90.0, 0.0, 0.0), 16)
	var pivot := Node3D.new()
	pivot.name = needle_name
	pivot.position = pos + Vector3(0.0, 0.0, -0.014)
	parent.add_child(pivot)
	_add_mesh_box(pivot, Vector3(0.006, rad * 0.78, 0.004), Vector3(0.0, rad * 0.32, 0.0), mat_needle)
	_add_mesh_cyl(pivot, 0.008, 0.008, Vector3.ZERO, mat_bezel, Vector3(90.0, 0.0, 0.0), 10)

func _build_cockpit(mat_dark: Material, mat_metal: Material) -> void:
	var cockpit := Node3D.new()
	cockpit.name = "CockpitInterior"
	add_child(cockpit)

	var mat_wood := _make_mat(Color(0.36, 0.21, 0.11), 0.55, 0.04)
	var mat_fabric := _make_mat(Color(0.76, 0.70, 0.56), 0.85, 0.0)
	var mat_leather := _make_mat(Color(0.34, 0.20, 0.12), 0.72, 0.02)
	var mat_carpet := _make_mat(Color(0.16, 0.15, 0.14), 0.92, 0.0)
	var mat_brass := _make_mat(Color(0.74, 0.60, 0.28), 0.35, 0.65)
	var mat_dial := _make_mat(Color(0.06, 0.07, 0.09), 0.40, 0.10)
	var mat_needle := _make_mat(Color(0.98, 0.96, 0.90), 0.30, 0.0)
	var mat_red_knob := _make_mat(Color(0.84, 0.16, 0.14), 0.35, 0.08)
	var mat_sky_att := _make_mat(Color(0.20, 0.54, 0.86), 0.45, 0.0)
	var mat_gnd_att := _make_mat(Color(0.48, 0.32, 0.16), 0.55, 0.0)

	# Punto di vista pilota (Prima Persona)
	var cam_mount := Marker3D.new()
	cam_mount.name = "CockpitCameraMount"
	cam_mount.position = Vector3(0.0, 0.66, 1.12)
	cockpit.add_child(cam_mount)

	# Rivestimenti interni (tappetino, pareti in tela beige)
	_add_mesh_box(cockpit, Vector3(0.96, 0.02, 2.20), Vector3(0.0, -0.325, 1.18), mat_carpet)
	for side in [-1.0, 1.0]:
		_add_mesh_box(cockpit, Vector3(0.02, 0.72, 2.25), Vector3(side * 0.485, 0.06, 1.15), mat_fabric)
		_add_mesh_box(cockpit, Vector3(0.06, 0.05, 2.25), Vector3(side * 0.48, 0.44, 1.15), mat_leather) # Bracciolo/bordo

	# Cruscotto in legno caldo + palpebra antiriflesso superiore
	_add_mesh_box(cockpit, Vector3(0.98, 0.38, 0.07), Vector3(0.0, 0.25, 2.20), mat_wood)
	_add_mesh_box(cockpit, Vector3(0.88, 0.28, 0.02), Vector3(0.0, 0.26, 2.16), mat_dark)
	_add_mesh_box(cockpit, Vector3(1.02, 0.05, 0.22), Vector3(0.0, 0.45, 2.24), mat_dark)

	# Bussola magnetica sopra la palpebra
	_add_mesh_cyl(cockpit, 0.042, 0.055, Vector3(0.0, 0.505, 2.22), mat_dark, Vector3.ZERO, 14)
	_add_mesh_cyl(cockpit, 0.032, 0.012, Vector3(0.0, 0.505, 2.185), mat_dial, Vector3(90.0, 0.0, 0.0), 12)
	_add_mesh_box(cockpit, Vector3(0.005, 0.030, 0.004), Vector3(0.0, 0.505, 2.176), mat_needle)

	# 4 Strumenti analogici 3D sul cruscotto (da sinistra +X a destra -X: ASI, Orizzonte, ALT, RPM)
	_add_cockpit_gauge(cockpit, Vector3(0.30, 0.28, 2.15), 0.062, mat_brass, mat_dial, mat_needle, "CockpitNeedleASI")
	_add_cockpit_gauge(cockpit, Vector3(-0.10, 0.28, 2.15), 0.062, mat_brass, mat_dial, mat_needle, "CockpitNeedleALT")
	_add_cockpit_gauge(cockpit, Vector3(-0.30, 0.28, 2.15), 0.058, mat_brass, mat_dial, mat_needle, "CockpitNeedleRPM")

	# Orizzonte artificiale 3D animato (posizionato a x = +0.10)
	_add_mesh_cyl(cockpit, 0.072, 0.016, Vector3(0.10, 0.28, 2.15), mat_brass, Vector3(90.0, 0.0, 0.0), 16)
	var att_ball := Node3D.new()
	att_ball.name = "CockpitAttitudeBall"
	att_ball.position = Vector3(0.10, 0.28, 2.142)
	cockpit.add_child(att_ball)
	_add_mesh_box(att_ball, Vector3(0.10, 0.05, 0.008), Vector3(0.0, 0.025, 0.0), mat_sky_att)
	_add_mesh_box(att_ball, Vector3(0.10, 0.05, 0.008), Vector3(0.0, -0.025, 0.0), mat_gnd_att)
	_add_mesh_box(att_ball, Vector3(0.10, 0.006, 0.012), Vector3.ZERO, mat_needle)
	# Riferimento fisso centrale dell'orizzonte
	_add_mesh_box(cockpit, Vector3(0.055, 0.007, 0.005), Vector3(0.10, 0.28, 2.132), mat_red_knob)

	# Cloche centrale animata (CockpitStick)
	var stick := Node3D.new()
	stick.name = "CockpitStick"
	stick.position = Vector3(0.0, -0.31, 1.66)
	cockpit.add_child(stick)
	_add_mesh_cyl(stick, 0.016, 0.44, Vector3(0.0, 0.22, 0.0), mat_metal, Vector3.ZERO, 10)
	_add_mesh_cyl(stick, 0.024, 0.13, Vector3(0.0, 0.44, 0.0), mat_dark, Vector3.ZERO, 10)
	_add_mesh_cyl(stick, 0.014, 0.018, Vector3(0.0, 0.51, 0.0), mat_red_knob, Vector3.ZERO, 10)

	# Manetta laterale sinistra animata (CockpitThrottle, lato +X tipico Piper J-3)
	_add_mesh_box(cockpit, Vector3(0.05, 0.10, 0.20), Vector3(0.45, 0.14, 1.82), mat_dark)
	var thr_piv := Node3D.new()
	thr_piv.name = "CockpitThrottle"
	thr_piv.position = Vector3(0.43, 0.14, 1.82)
	cockpit.add_child(thr_piv)
	_add_mesh_cyl(thr_piv, 0.008, 0.16, Vector3(0.0, 0.08, 0.0), mat_metal, Vector3.ZERO, 8)
	_add_mesh_cyl(thr_piv, 0.022, 0.045, Vector3(-0.018, 0.16, 0.0), mat_red_knob, Vector3(0.0, 0.0, 90.0), 10)

	# Pedaliera timone
	for side in [-1.0, 1.0]:
		_add_mesh_box(cockpit, Vector3(0.08, 0.14, 0.02), Vector3(side * 0.18, -0.22, 2.18), mat_metal, Vector3(-18.0, 0.0, 0.0))

	# Sedile pilota in pelle (dietro la telecamera)
	_add_mesh_box(cockpit, Vector3(0.56, 0.09, 0.50), Vector3(0.0, -0.26, 1.08), mat_leather)
	_add_mesh_box(cockpit, Vector3(0.54, 0.62, 0.09), Vector3(0.0, 0.06, 0.80), mat_leather, Vector3(-10.0, 0.0, 0.0))
