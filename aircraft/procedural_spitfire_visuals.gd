class_name ProceduralSpitfireVisuals
extends Node3D

# Modello 3D procedurale dello Supermarine Spitfire Mk.IX usando solo MeshInstance3D (zero CSG).
# Espone tutti i nodi pivot standard di plane.gd:
# PropellerPivot, LeftAileron, RightAileron, LeftFlap, RightFlap, Elevator, Rudder,
# Wheel0..2, WheelSpin0..2, WheelSmoke0..2, WingtipTrail0..1, ContactPoints.

var prop_blur_mat: StandardMaterial3D = null
var _built: bool = false
var _gear_pivots: Array[Node3D] = []
var _gear_wheel_nodes: Array[Node3D] = []
var _gear_retract_angles_deg: Array[float] = []
var _gear_wheel_stow_angles_deg: Array[float] = []
var _cockpit_gear_lever: Node3D = null
var _cockpit_gear_light_mat: StandardMaterial3D = null

func _make_mat(col: Color, rough: float = 0.45, metal: float = 0.08, transp: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if transp:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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

func _add_cyl(parent: Node3D, top_rad: float, bot_rad: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_rad
	mesh.bottom_radius = bot_rad
	mesh.height = h
	mesh.radial_segments = segs
	mesh.rings = 1
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_sphere(parent: Node3D, rad: float, scale_vec: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = rad
	mesh.height = rad * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = mat
	mi.mesh = mesh
	mi.scale = scale_vec
	mi.position = pos
	parent.add_child(mi)
	return mi

func _add_roundel(parent: Node3D, pos: Vector3, rot_deg: Vector3, radius: float, mat_blue: Material, mat_white: Material, mat_red: Material) -> void:
	_add_cyl(parent, radius, radius, 0.015, pos, mat_blue, rot_deg, 20)
	_add_cyl(parent, radius * 0.64, radius * 0.64, 0.020, pos, mat_white, rot_deg, 20)
	_add_cyl(parent, radius * 0.30, radius * 0.30, 0.025, pos, mat_red, rot_deg, 16)

func build(stats: PlaneData, wheel_positions: Array[Vector3]) -> void:
	if _built:
		return
	_built = true
	name = "SpitfireVisuals"

	# Livrea classica RAF Battle of Britain (verde oliva + terra scura + ventre azzurro cielo)
	var mat_green := _make_mat(Color(0.24, 0.33, 0.20), 0.50, 0.08)
	var mat_earth := _make_mat(Color(0.42, 0.32, 0.20), 0.52, 0.06)
	var mat_sky := _make_mat(Color(0.68, 0.77, 0.72), 0.48, 0.05)
	var mat_yellow := _make_mat(Color(0.95, 0.78, 0.14), 0.42, 0.05)
	var mat_red := _make_mat(Color(0.76, 0.16, 0.14), 0.40, 0.08)
	var mat_blue := _make_mat(Color(0.11, 0.21, 0.44), 0.45, 0.05)
	var mat_white := _make_mat(Color(0.92, 0.93, 0.90), 0.45, 0.05)
	var mat_dark := _make_mat(Color(0.14, 0.15, 0.17), 0.48, 0.25)
	var mat_metal := _make_mat(Color(0.30, 0.32, 0.36), 0.32, 0.72)
	var mat_glass := _make_mat(Color(0.18, 0.30, 0.40, 0.24), 0.10, 0.35, true)
	var mat_tire := _make_mat(Color(0.11, 0.11, 0.12), 0.85, 0.0)

	var tail_z: float = -stats.tail_distance
	var half_span: float = stats.wing_span * 0.5

	# =========================================================================
	# 1. FUSOLIERA AFFUSOLATA (COCKPIT CAVO 1P), MUSO MERLIN V12 E CANOPY A GOCCIA
	# =========================================================================
	# Sezione centrale fusoliera cava nella zona cockpit (z: -0.58 .. +0.76) + ventre sky
	_add_box(self, Vector3(0.86, 0.72, 1.04), Vector3(0.0, 0.06, 1.28), mat_green)  # Dorso davanti al cockpit
	_add_box(self, Vector3(0.86, 0.72, 0.42), Vector3(0.0, 0.06, -0.79), mat_green) # Dorso dietro al cockpit
	_add_box(self, Vector3(0.06, 0.72, 1.34), Vector3(0.40, 0.06, 0.09), mat_green) # Fiancata sx cockpit
	_add_box(self, Vector3(0.06, 0.72, 1.34), Vector3(-0.40, 0.06, 0.09), mat_green) # Fiancata dx cockpit
	_add_box(self, Vector3(0.84, 0.42, 2.8), Vector3(0.0, -0.44, 0.4), mat_sky)
	# Muso lungo e rastremato per il V12 Merlin
	_add_cyl(self, 0.36, 0.56, 2.65, Vector3(0.0, 0.02, 3.05), mat_green, Vector3(90.0, 0.0, 0.0), 14)
	_add_box(self, Vector3(0.72, 0.34, 2.2), Vector3(0.0, -0.34, 2.75), mat_sky)
	# Chiazza mimetica terra sul muso e dorso
	_add_box(self, Vector3(0.88, 0.26, 1.35), Vector3(0.0, 0.26, 2.35), mat_earth)
	# Presa d'aria carburatore sotto il muso
	_add_box(self, Vector3(0.30, 0.24, 1.05), Vector3(0.0, -0.58, 2.25), mat_sky)
	_add_box(self, Vector3(0.24, 0.18, 0.14), Vector3(0.0, -0.58, 2.78), mat_dark)

	# 6 tubi di scarico laterali per bancata (iconici del V12 Merlin)
	for side in [-1.0, 1.0]:
		for k in range(6):
			var ex_z: float = 2.05 + float(k) * 0.28
			_add_cyl(self, 0.045, 0.045, 0.22, Vector3(side * 0.44, 0.06, ex_z), mat_metal, Vector3(0.0, 0.0, 90.0), 8)

	# Cono di coda affusolato + fascia bianca/sky di riconoscimento RAF
	var rear_len: float = abs(tail_z) - 0.6
	_add_cyl(self, 0.54, 0.20, rear_len, Vector3(0.0, 0.06, -0.95 - rear_len * 0.5), mat_green, Vector3(90.0, 0.0, 0.0), 14)
	_add_cyl(self, 0.36, 0.31, 0.55, Vector3(0.0, 0.06, -3.15), mat_sky, Vector3(90.0, 0.0, 0.0), 14)

	# Coccarde RAF sui fianchi della fusoliera
	_add_roundel(self, Vector3(0.45, 0.06, -1.75), Vector3(0.0, 0.0, 90.0), 0.34, mat_blue, mat_white, mat_red)
	_add_roundel(self, Vector3(-0.45, 0.06, -1.75), Vector3(0.0, 0.0, 90.0), 0.34, mat_blue, mat_white, mat_red)

	# Canopy a goccia arretrato con parabrezza blindato e montanti metallici visibili anche in 1P
	_add_sphere(self, 0.42, Vector3(0.88, 0.92, 2.15), Vector3(0.0, 0.50, -0.15), mat_glass)
	# Vetro blindato frontale piatto + archi/montanti del parabrezza
	_add_box(self, Vector3(0.40, 0.36, 0.025), Vector3(0.0, 0.58, 0.72), mat_glass, Vector3(34.0, 0.0, 0.0))
	_add_box(self, Vector3(0.46, 0.038, 0.045), Vector3(0.0, 0.73, 0.62), mat_dark, Vector3(34.0, 0.0, 0.0)) # Arco sup. parabrezza
	for side in [-1.0, 1.0]:
		_add_box(self, Vector3(0.036, 0.38, 0.04), Vector3(side * 0.21, 0.58, 0.72), mat_dark, Vector3(34.0, 0.0, 0.0)) # Montanti frontali
		_add_box(self, Vector3(0.032, 0.34, 0.036), Vector3(side * 0.36, 0.58, 0.44), mat_dark, Vector3(12.0, 0.0, -side * 16.0)) # Montanti laterali
		_add_box(self, Vector3(0.035, 0.035, 1.24), Vector3(side * 0.38, 0.43, 0.08), mat_dark) # Binari scorrimento canopy
	# Specchietto retrovisore iconico sopra l'arco del parabrezza
	_add_box(self, Vector3(0.02, 0.07, 0.02), Vector3(0.0, 0.77, 0.61), mat_metal)
	_add_box(self, Vector3(0.11, 0.055, 0.03), Vector3(0.0, 0.81, 0.61), mat_dark)
	_add_box(self, Vector3(0.09, 0.04, 0.008), Vector3(0.0, 0.81, 0.592), mat_metal)
	# Spina dorsale dietro il canopy
	_add_box(self, Vector3(0.40, 0.34, 1.55), Vector3(0.0, 0.38, -1.45), mat_earth, Vector3(-11.0, 0.0, 0.0))
	# Antenna radio dorsale
	_add_cyl(self, 0.015, 0.03, 0.75, Vector3(0.0, 0.80, -1.35), mat_dark, Vector3(-12.0, 0.0, 0.0), 8)

	# 1b. INTERNO COCKPIT SPITFIRE MK.IX (RAF Grey-Green, mirino a riflessione, cloche ad anello, manetta)
	_build_cockpit(mat_dark, mat_metal, mat_glass)

	# =========================================================================
	# 2. ELICA TRIPALA + OGIVA ROSSA A PUNTA + DISCO MOTION BLUR
	# =========================================================================
	var propeller_pivot := Node3D.new()
	propeller_pivot.name = "PropellerPivot"
	propeller_pivot.position = Vector3(0.0, 0.02, 4.42)
	add_child(propeller_pivot)

	# Ogiva appuntita bicolore (rosso + base bianca)
	_add_cyl(propeller_pivot, 0.0, 0.36, 0.72, Vector3(0.0, 0.0, 0.32), mat_red, Vector3(90.0, 0.0, 0.0), 16)
	_add_cyl(propeller_pivot, 0.36, 0.36, 0.08, Vector3(0.0, 0.0, -0.02), mat_white, Vector3(90.0, 0.0, 0.0), 16)

	# 3 pale nere a 120° con punte gialle
	for b in range(3):
		var blade_holder := Node3D.new()
		blade_holder.rotation_degrees.z = float(b) * 120.0
		propeller_pivot.add_child(blade_holder)
		_add_box(blade_holder, Vector3(0.18, 1.38, 0.04), Vector3(0.0, 0.72, 0.02), mat_dark, Vector3(0.0, 12.0, 0.0))
		_add_box(blade_holder, Vector3(0.18, 0.18, 0.045), Vector3(0.0, 1.34, 0.02), mat_yellow, Vector3(0.0, 12.0, 0.0))

	prop_blur_mat = _make_mat(Color(0.82, 0.85, 0.88, 0.0), 0.2, 0.1, true)
	_add_cyl(propeller_pivot, 1.44, 1.44, 0.02, Vector3(0.0, 0.0, 0.02), prop_blur_mat, Vector3(90.0, 0.0, 0.0), 24)

	# =========================================================================
	# 3. ALI BASSE ELLITTICHE CON DIEDRO, COCCARDE RAF, RADIATORE, FLAP E ALETTONI
	# =========================================================================
	var wing_y: float = stats.wing_height
	var dihedral_rad: float = deg_to_rad(stats.dihedral_deg)
	var span_tan: float = tan(dihedral_rad)

	# 4 segmenti per semiala che approssimano la celebre pianta ellittica dello Spitfire
	# [x_start_ratio, x_end_ratio, chord, z_offset, thickness, mat_top]
	var wing_segs: Array = [
		[0.05, 0.32, 2.35, 0.72, 0.22, mat_green],
		[0.32, 0.62, 1.98, 0.78, 0.18, mat_earth],
		[0.62, 0.86, 1.42, 0.84, 0.13, mat_green],
		[0.86, 1.00, 0.78, 0.88, 0.09, mat_earth]
	]

	for side in [-1.0, 1.0]:
		var wing_rot_z: float = side * stats.dihedral_deg
		for seg in wing_segs:
			var x0: float = seg[0] * half_span
			var x1: float = seg[1] * half_span
			var seg_w: float = x1 - x0
			var x_mid: float = 0.5 * (x0 + x1)
			var y_mid: float = wing_y + x_mid * span_tan
			var chord: float = seg[2]
			var z_mid: float = seg[3]
			var thick: float = seg[4]
			var top_mat: Material = seg[5]

			# Superficie superiore mimetica + ventre sky
			_add_box(self, Vector3(seg_w + 0.06, thick * 0.60, chord), Vector3(side * x_mid, y_mid + thick * 0.22, z_mid), top_mat, Vector3(0.0, 0.0, wing_rot_z))
			_add_box(self, Vector3(seg_w + 0.06, thick * 0.45, chord * 0.96), Vector3(side * x_mid, y_mid - thick * 0.22, z_mid), mat_sky, Vector3(0.0, 0.0, wing_rot_z))

		# Bordo d'attacco giallo (riconoscimento RAF) + punta alare arrotondata
		var le_x: float = half_span * 0.58
		_add_box(self, Vector3(half_span * 0.55, 0.09, 0.14), Vector3(side * le_x, wing_y + le_x * span_tan, 1.72), mat_yellow, Vector3(0.0, 0.0, wing_rot_z))
		var tip_x: float = half_span
		var tip_y: float = wing_y + tip_x * span_tan
		_add_sphere(self, 0.36, Vector3(0.65, 0.14, 1.0), Vector3(side * tip_x, tip_y, 0.88), mat_green)

		# Coccarda RAF sulla parte superiore dell'ala
		var rnd_x: float = half_span * 0.62
		var rnd_y: float = wing_y + rnd_x * span_tan + 0.11
		_add_roundel(self, Vector3(side * rnd_x, rnd_y, 0.84), Vector3(0.0, 0.0, wing_rot_z), 0.56, mat_blue, mat_white, mat_red)

		# Radiatore rettangolare sotto l'ala (iconico sotto le ali dello Spitfire)
		var rad_x: float = half_span * 0.28
		_add_box(self, Vector3(0.58, 0.30, 1.15), Vector3(side * rad_x, wing_y + rad_x * span_tan - 0.22, 0.45), mat_sky)
		_add_box(self, Vector3(0.50, 0.22, 0.08), Vector3(side * rad_x, wing_y + rad_x * span_tan - 0.22, 1.02), mat_dark)

		# Flap (sezione interna bordo d'uscita)
		var flap_x: float = half_span * 0.24
		var flap_piv := Node3D.new()
		flap_piv.name = "LeftFlap" if side > 0.0 else "RightFlap"
		flap_piv.position = Vector3(side * flap_x, wing_y + flap_x * span_tan - 0.02, -0.35)
		flap_piv.rotation_degrees.z = wing_rot_z
		add_child(flap_piv)
		_add_box(flap_piv, Vector3(half_span * 0.32, 0.07, 0.42), Vector3(0.0, 0.0, -0.20), mat_green)

		# Alettone (sezione esterna bordo d'uscita)
		var ail_x: float = half_span * 0.68
		var ail_piv := Node3D.new()
		ail_piv.name = "LeftAileron" if side > 0.0 else "RightAileron"
		ail_piv.position = Vector3(side * ail_x, wing_y + ail_x * span_tan, 0.02)
		ail_piv.rotation_degrees.z = wing_rot_z
		add_child(ail_piv)
		_add_box(ail_piv, Vector3(half_span * 0.36, 0.07, 0.36), Vector3(0.0, 0.0, -0.17), mat_earth)

	# =========================================================================
	# 4. IMPENNAGGIO ARROTONDATO STILE SPITFIRE (EQUILIBRATORE + DERIVA)
	# =========================================================================
	_add_box(self, Vector3(3.2, 0.11, 0.72), Vector3(0.0, 0.12, tail_z + 0.15), mat_green)
	_add_sphere(self, 0.34, Vector3(0.75, 0.16, 1.0), Vector3(1.62, 0.12, tail_z + 0.12), mat_green)
	_add_sphere(self, 0.34, Vector3(0.75, 0.16, 1.0), Vector3(-1.62, 0.12, tail_z + 0.12), mat_green)

	var elevator_pivot := Node3D.new()
	elevator_pivot.name = "Elevator"
	elevator_pivot.position = Vector3(0.0, 0.12, tail_z - 0.22)
	add_child(elevator_pivot)
	_add_box(elevator_pivot, Vector3(3.05, 0.08, 0.42), Vector3(0.0, 0.0, -0.20), mat_earth)

	# Deriva verticale arrotondata + timone (bandierina RAF rossa/bianca/blu)
	_add_box(self, Vector3(0.11, 1.15, 0.85), Vector3(0.0, 0.78, tail_z + 0.18), mat_green)
	_add_sphere(self, 0.42, Vector3(0.15, 0.95, 1.0), Vector3(0.0, 1.28, tail_z - 0.05), mat_green)

	var rudder_pivot := Node3D.new()
	rudder_pivot.name = "Rudder"
	rudder_pivot.position = Vector3(0.0, 0.78, tail_z - 0.24)
	add_child(rudder_pivot)
	_add_box(rudder_pivot, Vector3(0.09, 1.25, 0.48), Vector3(0.0, 0.05, -0.24), mat_earth)
	# Flash RAF sulla deriva
	_add_box(rudder_pivot, Vector3(0.11, 0.65, 0.12), Vector3(0.0, 0.02, -0.08), mat_red)
	_add_box(rudder_pivot, Vector3(0.11, 0.65, 0.12), Vector3(0.0, 0.02, -0.20), mat_white)
	_add_box(rudder_pivot, Vector3(0.11, 0.65, 0.12), Vector3(0.0, 0.02, -0.32), mat_blue)

	# =========================================================================
	# 5. CARRELLO BICICLO RETRAIBILE OUTWARD (GAMBE PRINCIPALI + RUOTINO FISSO)
	# =========================================================================
	_gear_pivots.clear()
	_gear_wheel_nodes.clear()
	_gear_retract_angles_deg.clear()
	_gear_wheel_stow_angles_deg.clear()

	for i in range(wheel_positions.size()):
		var wp: Vector3 = wheel_positions[i]
		var is_aux: bool = (i == 2)
		var w_rad: float = 0.20 if is_aux else 0.36
		var w_thick: float = 0.11 if is_aux else 0.22

		var wheel_node := Node3D.new()
		wheel_node.name = "Wheel%d" % i

		if not is_aux:
			var side_s: float = sign(wp.x)
			var anchor := Vector3(side_s * 0.55, wing_y - 0.05, wp.z - 0.05)
			var wheel_world := Vector3(wp.x, wp.y + w_rad, wp.z)
			var rel_wheel: Vector3 = wheel_world - anchor
			var rel_mid: Vector3 = rel_wheel * 0.5
			var strut_len: float = rel_wheel.length()
			var tilt_z: float = -side_s * rad_to_deg(atan2(abs(rel_wheel.x), max(0.2, -rel_wheel.y)))

			var gear_pivot := Node3D.new()
			gear_pivot.name = "GearPivot%d" % i
			gear_pivot.position = anchor
			add_child(gear_pivot)

			# Gamba oleopneumatica e sportello/carenatura solidali al pivot
			_add_cyl(gear_pivot, 0.055, 0.048, strut_len, rel_mid, mat_metal, Vector3(0.0, 0.0, tilt_z), 10)
			_add_box(gear_pivot, Vector3(0.05, strut_len * 0.72, 0.24), rel_mid + Vector3(side_s * 0.06, 0.05, 0.0), mat_sky, Vector3(0.0, 0.0, tilt_z))

			# Ruota figlia del pivot in coordinate locali (asse Y locale verso l'alto a riposo)
			wheel_node.position = rel_wheel
			gear_pivot.add_child(wheel_node)

			# Angolo di retrazione outward parallelo al diedro alare (+5.5° per incasso a filo)
			var elev_from_horiz_deg: float = rad_to_deg(atan2(max(0.2, -rel_wheel.y), max(0.01, abs(rel_wheel.x))))
			var retract_deg: float = side_s * (elev_from_horiz_deg + stats.dihedral_deg + 5.5)
			var wheel_stow_deg: float = side_s * (90.0 + stats.dihedral_deg) - retract_deg

			_gear_pivots.append(gear_pivot)
			_gear_wheel_nodes.append(wheel_node)
			_gear_retract_angles_deg.append(retract_deg)
			_gear_wheel_stow_angles_deg.append(wheel_stow_deg)

			# Vano carrello scuro incassato nel ventre alare (pozzetto ruota + scasso gamba)
			var ret_rad: float = deg_to_rad(retract_deg)
			var well_x: float = anchor.x + rel_wheel.x * cos(ret_rad) - rel_wheel.y * sin(ret_rad)
			var well_y: float = wing_y + abs(well_x) * span_tan - 0.105
			var wing_rot_z: float = side_s * stats.dihedral_deg
			_add_cyl(self, w_rad + 0.05, w_rad + 0.05, 0.024, Vector3(well_x, well_y, wp.z), mat_dark, Vector3(0.0, 0.0, wing_rot_z), 16)
			var slot_x: float = 0.5 * (anchor.x + well_x)
			var slot_y: float = wing_y + abs(slot_x) * span_tan - 0.105
			_add_box(self, Vector3(abs(well_x - anchor.x), 0.022, 0.22), Vector3(slot_x, slot_y, wp.z - 0.02), mat_dark, Vector3(0.0, 0.0, wing_rot_z))
		else:
			_add_cyl(self, 0.035, 0.03, 0.48, Vector3(0.0, wp.y + 0.34, wp.z), mat_metal, Vector3(-16.0, 0.0, 0.0), 8)
			wheel_node.position = Vector3(wp.x, wp.y + w_rad, wp.z)
			add_child(wheel_node)

		var spin_node := Node3D.new()
		spin_node.name = "WheelSpin%d" % i
		wheel_node.add_child(spin_node)
		_add_cyl(spin_node, w_rad, w_rad, w_thick, Vector3.ZERO, mat_tire, Vector3(0.0, 0.0, 90.0), 14)
		_add_cyl(spin_node, w_rad * 0.48, w_rad * 0.48, w_thick + 0.02, Vector3.ZERO, mat_metal, Vector3(0.0, 0.0, 90.0), 10)

		var smoke := CPUParticles3D.new()
		smoke.name = "WheelSmoke%d" % i
		smoke.position = Vector3(0.0, -w_rad + 0.05, -0.1)
		smoke.emitting = false
		smoke.amount = 18
		smoke.lifetime = 0.55
		smoke.local_coords = false
		smoke.direction = Vector3(0.0, 0.4, -1.0)
		smoke.spread = 32.0
		smoke.initial_velocity_min = 1.0
		smoke.initial_velocity_max = 3.0
		smoke.gravity = Vector3(0.0, 1.2, 0.0)
		var sm_mesh := SphereMesh.new()
		sm_mesh.radius = 0.22
		sm_mesh.height = 0.44
		sm_mesh.material = _make_mat(Color(0.88, 0.88, 0.90, 0.42), 1.0, 0.0, true)
		smoke.mesh = sm_mesh
		wheel_node.add_child(smoke)

	# Scie di condensazione alle punte alari ellittiche
	for side_idx in range(2):
		var s: float = 1.0 if side_idx == 0 else -1.0
		var trail := CPUParticles3D.new()
		trail.name = "WingtipTrail%d" % side_idx
		trail.position = Vector3(s * half_span, wing_y + half_span * span_tan, 0.65)
		trail.emitting = false
		trail.amount = 42
		trail.lifetime = 0.70
		trail.local_coords = false
		trail.direction = Vector3(0.0, 0.0, -1.0)
		trail.spread = 2.0
		trail.initial_velocity_min = 0.2
		trail.initial_velocity_max = 0.5
		trail.gravity = Vector3.ZERO
		var tr_mesh := SphereMesh.new()
		tr_mesh.radius = 0.07
		tr_mesh.height = 0.14
		tr_mesh.material = _make_mat(Color(0.96, 0.98, 1.0, 0.42), 1.0, 0.0, true)
		trail.mesh = tr_mesh
		add_child(trail)

	# Punti di contatto strutturale (ogiva/elica, coda, punte alari)
	var contact_group := Node3D.new()
	contact_group.name = "ContactPoints"
	add_child(contact_group)
	var cps: Array[Vector3] = [
		Vector3(0.0, -0.15, 4.9),
		Vector3(0.0, -0.65, 1.0), # Pancia fusoliera (belly landing)
		Vector3(0.0, -0.35, tail_z - 0.5),
		Vector3(half_span, wing_y + half_span * span_tan, 0.85),
		Vector3(-half_span, wing_y + half_span * span_tan, 0.85)
	]
	for idx in range(cps.size()):
		var mk := Marker3D.new()
		mk.name = "CP%d" % idx
		mk.position = cps[idx]
		contact_group.add_child(mk)

	set_gear_state(1.0)

func set_gear_state(gear_ratio: float) -> void:
	var clamped: float = clampf(gear_ratio, 0.0, 1.0)
	var t: float = smoothstep(0.0, 1.0, clamped)
	var retract_factor: float = 1.0 - t

	for i in range(_gear_pivots.size()):
		_gear_pivots[i].rotation_degrees.z = _gear_retract_angles_deg[i] * retract_factor
		_gear_wheel_nodes[i].rotation_degrees.z = _gear_wheel_stow_angles_deg[i] * retract_factor

	if _cockpit_gear_lever:
		_cockpit_gear_lever.rotation_degrees.x = lerpf(-28.0, 28.0, t)

	if _cockpit_gear_light_mat:
		if clamped >= 0.99:
			_cockpit_gear_light_mat.albedo_color = Color(0.14, 0.90, 0.24)
			_cockpit_gear_light_mat.emission = Color(0.12, 0.95, 0.22)
			_cockpit_gear_light_mat.emission_energy_multiplier = 2.2
		elif clamped <= 0.01:
			_cockpit_gear_light_mat.albedo_color = Color(0.28, 0.06, 0.06)
			_cockpit_gear_light_mat.emission = Color(0.35, 0.05, 0.05)
			_cockpit_gear_light_mat.emission_energy_multiplier = 0.25
		else:
			_cockpit_gear_light_mat.albedo_color = Color(0.98, 0.66, 0.12)
			_cockpit_gear_light_mat.emission = Color(1.0, 0.62, 0.10)
			_cockpit_gear_light_mat.emission_energy_multiplier = 2.0

func _add_cockpit_gauge(parent: Node3D, pos: Vector3, rad: float, mat_bezel: Material, mat_face: Material, mat_needle: Material, needle_name: String = "") -> void:
	_add_cyl(parent, rad + 0.006, rad + 0.006, 0.012, pos, mat_bezel, Vector3(90.0, 0.0, 0.0), 14)
	_add_cyl(parent, rad, rad, 0.014, pos + Vector3(0.0, 0.0, -0.003), mat_face, Vector3(90.0, 0.0, 0.0), 14)
	var pivot := Node3D.new()
	if not needle_name.is_empty():
		pivot.name = needle_name
	pivot.position = pos + Vector3(0.0, 0.0, -0.012)
	parent.add_child(pivot)
	_add_box(pivot, Vector3(0.005, rad * 0.78, 0.004), Vector3(0.0, rad * 0.32, 0.0), mat_needle)
	_add_cyl(pivot, 0.006, 0.006, 0.006, Vector3.ZERO, mat_bezel, Vector3(90.0, 0.0, 0.0), 8)

func _build_cockpit(mat_dark: Material, mat_metal: Material, mat_glass: Material) -> void:
	var cockpit := Node3D.new()
	cockpit.name = "CockpitInterior"
	add_child(cockpit)

	var mat_raf_int := _make_mat(Color(0.36, 0.45, 0.37), 0.65, 0.12) # RAF Interior Grey-Green
	var mat_panel := _make_mat(Color(0.09, 0.10, 0.11), 0.55, 0.18)
	var mat_dial := _make_mat(Color(0.04, 0.05, 0.06), 0.40, 0.10)
	var mat_needle := _make_mat(Color(0.95, 0.96, 0.90), 0.25, 0.0)
	var mat_leather := _make_mat(Color(0.28, 0.17, 0.10), 0.72, 0.02)
	var mat_sky_att := _make_mat(Color(0.18, 0.48, 0.80), 0.45, 0.0)
	var mat_gnd_att := _make_mat(Color(0.42, 0.28, 0.14), 0.55, 0.0)
	var mat_reticle := StandardMaterial3D.new()
	mat_reticle.albedo_color = Color(1.0, 0.68, 0.18, 0.90)
	mat_reticle.emission_enabled = true
	mat_reticle.emission = Color(1.0, 0.62, 0.12)
	mat_reticle.emission_energy_multiplier = 2.4
	mat_reticle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_reticle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Punto di vista pilota Spitfire (Prima Persona)
	var cam_mount := Marker3D.new()
	cam_mount.name = "CockpitCameraMount"
	cam_mount.position = Vector3(0.0, 0.67, -0.02)
	cockpit.add_child(cam_mount)

	# Vasca interna RAF Interior Grey-Green (pavimento, pareti laterali, bordi superiori)
	_add_box(cockpit, Vector3(0.74, 0.05, 1.32), Vector3(0.0, -0.25, 0.09), mat_raf_int)
	for side in [-1.0, 1.0]:
		_add_box(cockpit, Vector3(0.025, 0.66, 1.32), Vector3(side * 0.358, 0.08, 0.09), mat_raf_int)
		_add_box(cockpit, Vector3(0.055, 0.04, 1.32), Vector3(side * 0.355, 0.41, 0.09), mat_dark) # Bordo imbottito

	# Pannello strumenti RAF nero opaco + palpebra antiriflesso
	_add_box(cockpit, Vector3(0.70, 0.44, 0.05), Vector3(0.0, 0.22, 0.68), mat_panel)
	_add_box(cockpit, Vector3(0.46, 0.30, 0.02), Vector3(0.0, 0.27, 0.65), mat_dark) # Blocco centrale "Blind Flying"
	_add_box(cockpit, Vector3(0.72, 0.045, 0.22), Vector3(0.0, 0.44, 0.72), mat_dark)

	# Strumenti 3D RAF (fila superiore: ASI, Orizzonte Artificiale, ALT; fila inferiore: RPM + 2 secondari)
	_add_cockpit_gauge(cockpit, Vector3(0.145, 0.33, 0.635), 0.052, mat_metal, mat_dial, mat_needle, "CockpitNeedleASI")
	_add_cockpit_gauge(cockpit, Vector3(-0.145, 0.33, 0.635), 0.052, mat_metal, mat_dial, mat_needle, "CockpitNeedleALT")
	_add_cockpit_gauge(cockpit, Vector3(0.145, 0.19, 0.635), 0.048, mat_metal, mat_dial, mat_needle, "CockpitNeedleRPM")
	_add_cockpit_gauge(cockpit, Vector3(-0.145, 0.19, 0.635), 0.048, mat_metal, mat_dial, mat_needle) # Boost / Pressione
	_add_cockpit_gauge(cockpit, Vector3(0.27, 0.26, 0.648), 0.040, mat_metal, mat_dial, mat_needle)  # Carburante
	_add_cockpit_gauge(cockpit, Vector3(-0.27, 0.26, 0.648), 0.040, mat_metal, mat_dial, mat_needle) # Temperatura

	# Orizzonte artificiale centrale 3D animato
	_add_cyl(cockpit, 0.060, 0.060, 0.014, Vector3(0.0, 0.33, 0.635), mat_metal, Vector3(90.0, 0.0, 0.0), 16)
	var att_ball := Node3D.new()
	att_ball.name = "CockpitAttitudeBall"
	att_ball.position = Vector3(0.0, 0.33, 0.628)
	cockpit.add_child(att_ball)
	_add_box(att_ball, Vector3(0.088, 0.044, 0.008), Vector3(0.0, 0.022, 0.0), mat_sky_att)
	_add_box(att_ball, Vector3(0.088, 0.044, 0.008), Vector3(0.0, -0.022, 0.0), mat_gnd_att)
	_add_box(att_ball, Vector3(0.088, 0.005, 0.011), Vector3.ZERO, mat_needle)
	_add_box(cockpit, Vector3(0.048, 0.006, 0.005), Vector3(0.0, 0.33, 0.620), mat_reticle)

	# Mirino a riflessione RAF Mk.II sopra la palpebra (iconico dello Spitfire)
	_add_box(cockpit, Vector3(0.09, 0.08, 0.14), Vector3(0.0, 0.49, 0.64), mat_dark)
	_add_box(cockpit, Vector3(0.11, 0.10, 0.008), Vector3(0.0, 0.58, 0.60), mat_glass, Vector3(42.0, 0.0, 0.0)) # Vetro combinatore
	# Reticolo luminoso ambra sul mirino
	_add_box(cockpit, Vector3(0.046, 0.003, 0.003), Vector3(0.0, 0.585, 0.594), mat_reticle)
	_add_box(cockpit, Vector3(0.003, 0.046, 0.003), Vector3(0.0, 0.585, 0.594), mat_reticle)
	_add_cyl(cockpit, 0.005, 0.005, 0.004, Vector3(0.0, 0.585, 0.594), mat_reticle, Vector3(90.0, 0.0, 0.0), 10)

	# Cloche Spitfire ad anello ("Spade Grip") animata (CockpitStick)
	var stick := Node3D.new()
	stick.name = "CockpitStick"
	stick.position = Vector3(0.0, -0.23, 0.34)
	cockpit.add_child(stick)
	_add_cyl(stick, 0.015, 0.018, 0.42, Vector3(0.0, 0.21, 0.0), mat_dark, Vector3.ZERO, 10)
	# Anello "Spade Grip" (4 segmenti che formano l'impugnatura circolare tipica RAF)
	_add_box(stick, Vector3(0.10, 0.016, 0.018), Vector3(0.0, 0.42, 0.0), mat_dark)
	_add_box(stick, Vector3(0.10, 0.016, 0.018), Vector3(0.0, 0.52, 0.0), mat_dark)
	_add_box(stick, Vector3(0.018, 0.11, 0.018), Vector3(0.048, 0.47, 0.0), mat_dark)
	_add_box(stick, Vector3(0.018, 0.11, 0.018), Vector3(-0.048, 0.47, 0.0), mat_dark)
	_add_cyl(stick, 0.012, 0.012, 0.014, Vector3(0.0, 0.52, -0.01), mat_metal, Vector3(90.0, 0.0, 0.0), 8) # Pulsante sparo

	# Quadrante Manetta sinistro animato (CockpitThrottle, lato +X)
	_add_box(cockpit, Vector3(0.06, 0.12, 0.24), Vector3(0.32, 0.18, 0.38), mat_dark)
	var thr_piv := Node3D.new()
	thr_piv.name = "CockpitThrottle"
	thr_piv.position = Vector3(0.295, 0.18, 0.38)
	cockpit.add_child(thr_piv)
	_add_cyl(thr_piv, 0.008, 0.008, 0.16, Vector3(0.0, 0.08, 0.0), mat_metal, Vector3.ZERO, 8)
	_add_cyl(thr_piv, 0.020, 0.020, 0.042, Vector3(-0.016, 0.16, 0.0), mat_dark, Vector3(0.0, 0.0, 90.0), 10)

	# Leva carrello sul lato destro del cockpit (-X, opposto alla manetta)
	_add_box(cockpit, Vector3(0.05, 0.12, 0.14), Vector3(-0.32, 0.16, 0.36), mat_dark)
	_cockpit_gear_lever = Node3D.new()
	_cockpit_gear_lever.name = "CockpitGearLever"
	_cockpit_gear_lever.position = Vector3(-0.295, 0.16, 0.36)
	cockpit.add_child(_cockpit_gear_lever)
	_add_cyl(_cockpit_gear_lever, 0.007, 0.007, 0.13, Vector3(0.0, 0.065, 0.0), mat_metal, Vector3.ZERO, 8)
	_add_cyl(_cockpit_gear_lever, 0.016, 0.016, 0.032, Vector3(0.014, 0.13, 0.0), mat_dark, Vector3(0.0, 0.0, 90.0), 10)

	# Spia indicatore stato carrello sul pannello strumenti RAF (verde=GIÙ, ambra=transito, rosso scuro=SU)
	_cockpit_gear_light_mat = _make_mat(Color(0.14, 0.90, 0.24), 0.25, 0.0)
	_cockpit_gear_light_mat.emission_enabled = true
	_cockpit_gear_light_mat.emission = Color(0.12, 0.95, 0.22)
	_cockpit_gear_light_mat.emission_energy_multiplier = 2.2
	_add_cyl(cockpit, 0.018, 0.018, 0.012, Vector3(-0.24, 0.16, 0.648), mat_metal, Vector3(90.0, 0.0, 0.0), 12)
	_add_cyl(cockpit, 0.013, 0.013, 0.015, Vector3(-0.24, 0.16, 0.644), _cockpit_gear_light_mat, Vector3(90.0, 0.0, 0.0), 12)

	# Pedaliera + Sedile blindato con poggiatesta (dietro la telecamera)
	for side in [-1.0, 1.0]:
		_add_box(cockpit, Vector3(0.075, 0.13, 0.02), Vector3(side * 0.15, -0.16, 0.62), mat_metal, Vector3(-16.0, 0.0, 0.0))
	_add_box(cockpit, Vector3(0.46, 0.08, 0.42), Vector3(0.0, -0.20, -0.06), mat_leather)
	_add_box(cockpit, Vector3(0.44, 0.62, 0.07), Vector3(0.0, 0.12, -0.32), mat_raf_int, Vector3(-12.0, 0.0, 0.0))
	_add_box(cockpit, Vector3(0.24, 0.18, 0.08), Vector3(0.0, 0.50, -0.38), mat_leather) # Poggiatesta blindato
