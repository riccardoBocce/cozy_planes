extends CharacterBody3D

# --- Risorsa Dati Aereo ---
@export var stats: PlaneData

# Nodi collegati
@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

# Stato fisico 6-DOF (Velocità angolare locale: X=beccheggio, Y=imbardata, Z=rollio)
var angular_vel_local: Vector3 = Vector3.ZERO
var current_throttle: float = 0.0  # Parte a motore al minimo (0% di spinta)
var current_brake: float = 0.0     # Pressione progressiva sui freni delle ruote principali (0..1)
var current_flap: float = 0.0      # Estensione dei flap (0.0 = retratti, 1.0 = estesi al 100%)
var gear_deployed: bool = true     # Comando carrello (true = esteso, false = retratto)
var current_gear: float = 1.0      # Corsa attuale carrello (1.0 = esteso e bloccato, 0.0 = retratto)
var current_fuel: float = 100.0    # Carburante residuo (litri)
var is_refueling: bool = false     # Vero se l'aereo è all'interno della zona di rifornimento
var current_pitch_input: float = 0.0
var current_roll_input: float = 0.0
var current_rudder_input: float = 0.0
var buffet_time: float = 0.0

signal telemetry_updated(
	speed: float,
	cruise_speed: float,
	alt_msl: float,
	alt_agl: float,
	vert_speed: float,
	throttle: float,
	flap: float,
	fuel_ratio: float,
	is_refueling: bool,
	pitch_rad: float,
	roll_rad: float,
	is_braking: bool,
	is_stalling: bool
)
signal camera_mode_changed(is_first_person: bool)
signal gear_state_changed(deployed: bool, progress: float)

const PropellerAudioScript := preload("res://audio/propeller_audio.gd")
const FlightFoleyAudioScript := preload("res://audio/flight_foley_audio.gd")
const ProceduralPiperVisualsScript := preload("res://aircraft/procedural_piper_visuals.gd")
const ThrustModels := preload("res://aircraft/thrust_models.gd")

var original_spring_length: float = 15.5
var original_spring_y: float = 2.4
var prop_audio: Node = null
var foley_audio: FlightFoleyAudioScript = null
var visual_root: Node3D = null
var body_contact_points: Array[Vector3] = []
var wheel_visuals: Array[Node3D] = []
var wheel_rest_pos: Array[Vector3] = []
var wheel_spin_nodes: Array[Node3D] = []
var wheel_smoke: Array[CPUParticles3D] = []
var wingtip_trails: Array[CPUParticles3D] = []
var wheel_was_grounded: Array[bool] = [true, true, true]
var camera_impact_jolt: float = 0.0
var last_touchdown_vy: float = 0.0
var impact_warning_timer: float = 0.0
var impact_warning_text: String = ""

# Nodi delle parti mobili animate dell'aereo
var propeller_pivot: Node3D = null
var prop_blur_mat: StandardMaterial3D = null
var left_aileron_pivot: Node3D = null
var right_aileron_pivot: Node3D = null
var left_flap_pivot: Node3D = null
var right_flap_pivot: Node3D = null
var elevator_pivot: Node3D = null
var rudder_pivots: Array[Node3D] = []
var afterburner_nodes: Array[Node3D] = []

# Telecamera e strumenti animati del cockpit (Prima Persona)
var is_first_person: bool = false
var cockpit_camera_pivot: Node3D = null
var cockpit_camera: Camera3D = null
var cockpit_base_pos: Vector3 = Vector3(0.0, 0.66, 1.10)
var cockpit_camera_mount: Node3D = null
var cockpit_stick_pivot: Node3D = null
var cockpit_throttle_pivot: Node3D = null
var cockpit_asi_needle: Node3D = null
var cockpit_alt_needle: Node3D = null
var cockpit_rpm_needle: Node3D = null
var cockpit_att_ball: Node3D = null

func _ready() -> void:
	if not stats:
		stats = PlaneData.new()

	# Avvia l'aereo a terra completamente fermo in testata pista con manetta a 0%
	velocity = Vector3.ZERO
	current_throttle = 0.0
	current_fuel = stats.max_fuel
	wheel_was_grounded = [true, true, true]
 
	# Calcola l'inclinazione naturale a riposo sulle 3 ruote preservando la direzione della pista
	# (funziona sia per carrelli biciclo/taildragger sia per carrelli triciclo come l'F-15)
	var is_taildragger: bool = stats.main_gear_z >= stats.aux_gear_z
	var front_z: float = stats.main_gear_z if is_taildragger else stats.aux_gear_z
	var rear_z: float = stats.aux_gear_z if is_taildragger else stats.main_gear_z
	var front_y: float = stats.main_gear_y if is_taildragger else stats.aux_gear_y
	var rear_y: float = stats.aux_gear_y if is_taildragger else stats.main_gear_y
	var wheelbase: float = front_z - rear_z
	if wheelbase > 0.1:
		var current_yaw: float = global_transform.basis.get_euler().y
		var rest_pitch_rad: float = atan2(rear_y - front_y, wheelbase)
		global_transform.basis = Basis.from_euler(Vector3(-rest_pitch_rad, current_yaw, 0.0))

	if spring_arm:
		spring_arm.add_excluded_object(get_rid())
		original_spring_length = spring_arm.spring_length
		original_spring_y = spring_arm.position.y
		spring_arm.position.z = 0.0
		spring_arm.rotation.y = PI

	_setup_aircraft_visuals()
	if visual_root and visual_root.has_method("set_gear_state"):
		visual_root.set_gear_state(current_gear)
	_setup_cockpit_camera()
	_setup_body_contact_points()
	_setup_engine_audio()
	_setup_foley_audio()

# Carica la scena 3D definita in PlaneData o usa il modello procedurale Piper come fallback
func _setup_aircraft_visuals() -> void:
	if stats.visual_scene:
		var inst := stats.visual_scene.instantiate()
		if inst is Node3D:
			visual_root = inst
			add_child(visual_root)
			if visual_root.has_method("build"):
				visual_root.build(stats, _get_wheel_positions())
		else:
			inst.queue_free()

	if visual_root == null:
		var proc_vis: Node3D = ProceduralPiperVisualsScript.new()
		add_child(proc_vis)
		proc_vis.build(stats, _get_wheel_positions())
		visual_root = proc_vis

	_bind_visual_nodes()

# Collega automaticamente i pivot standard presenti in visual_root (per modelli procedurali o Blender/GLTF)
func _bind_visual_nodes() -> void:
	wheel_visuals.clear()
	wheel_rest_pos.clear()
	wheel_spin_nodes.clear()
	wheel_smoke.clear()
	wingtip_trails.clear()
	rudder_pivots.clear()
	afterburner_nodes.clear()

	if visual_root == null:
		return

	propeller_pivot = visual_root.find_child("PropellerPivot", true, false) as Node3D
	left_aileron_pivot = visual_root.find_child("LeftAileron", true, false) as Node3D
	right_aileron_pivot = visual_root.find_child("RightAileron", true, false) as Node3D
	left_flap_pivot = visual_root.find_child("LeftFlap", true, false) as Node3D
	right_flap_pivot = visual_root.find_child("RightFlap", true, false) as Node3D
	elevator_pivot = visual_root.find_child("Elevator", true, false) as Node3D
	for rudder_name in ["Rudder", "LeftRudder", "RightRudder"]:
		var r_node := visual_root.find_child(rudder_name, true, false) as Node3D
		if r_node:
			rudder_pivots.append(r_node)

	for i in range(2):
		var ab_node := visual_root.find_child("Afterburner%d" % i, true, false) as Node3D
		if ab_node:
			afterburner_nodes.append(ab_node)

	if "prop_blur_mat" in visual_root:
		prop_blur_mat = visual_root.prop_blur_mat

	for i in range(3):
		var w_node := visual_root.find_child("Wheel%d" % i, true, false) as Node3D
		wheel_visuals.append(w_node)
		wheel_rest_pos.append(w_node.position if w_node else Vector3.ZERO)
		wheel_spin_nodes.append(visual_root.find_child("WheelSpin%d" % i, true, false) as Node3D)
		wheel_smoke.append(visual_root.find_child("WheelSmoke%d" % i, true, false) as CPUParticles3D)

	for i in range(2):
		var trail := visual_root.find_child("WingtipTrail%d" % i, true, false) as CPUParticles3D
		if trail:
			wingtip_trails.append(trail)

	cockpit_camera_mount = visual_root.find_child("CockpitCameraMount", true, false) as Node3D
	cockpit_stick_pivot = visual_root.find_child("CockpitStick", true, false) as Node3D
	cockpit_throttle_pivot = visual_root.find_child("CockpitThrottle", true, false) as Node3D
	cockpit_asi_needle = visual_root.find_child("CockpitNeedleASI", true, false) as Node3D
	cockpit_alt_needle = visual_root.find_child("CockpitNeedleALT", true, false) as Node3D
	cockpit_rpm_needle = visual_root.find_child("CockpitNeedleRPM", true, false) as Node3D
	cockpit_att_ball = visual_root.find_child("CockpitAttitudeBall", true, false) as Node3D

func _setup_cockpit_camera() -> void:
	cockpit_base_pos = cockpit_camera_mount.position if cockpit_camera_mount else stats.cockpit_camera_offset
	cockpit_camera_pivot = Node3D.new()
	cockpit_camera_pivot.name = "CockpitCameraPivot"
	cockpit_camera_pivot.position = cockpit_base_pos
	cockpit_camera_pivot.rotation = Vector3(0.0, PI, 0.0)
	add_child(cockpit_camera_pivot)

	cockpit_camera = Camera3D.new()
	cockpit_camera.name = "CockpitCamera"
	cockpit_camera.fov = stats.cockpit_fov
	cockpit_camera.near = 0.04
	cockpit_camera.far = camera.far if camera else 4000.0
	cockpit_camera.current = false
	cockpit_camera_pivot.add_child(cockpit_camera)

	if camera:
		camera.current = true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_camera"):
		toggle_camera_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_gear"):
		toggle_gear()
		get_viewport().set_input_as_handled()

func toggle_gear() -> void:
	if not stats or not stats.has_retractable_gear:
		return
	# Weight-on-Wheels (squat switch): impedisce la retrazione mentre le ruote poggiano a terra
	if gear_deployed:
		var main_on_ground: bool = wheel_was_grounded[0] or wheel_was_grounded[1]
		var aux_on_ground: bool = stats.retractable_aux_gear and wheel_was_grounded[2]
		if main_on_ground or aux_on_ground:
			return
	gear_deployed = not gear_deployed
	gear_state_changed.emit(gear_deployed, current_gear)
	if foley_audio and foley_audio.has_method("play_gear_toggle"):
		foley_audio.play_gear_toggle(gear_deployed)

func toggle_camera_mode() -> void:
	set_first_person(not is_first_person)

func set_first_person(enabled: bool) -> void:
	is_first_person = enabled
	if cockpit_camera:
		cockpit_camera.current = enabled
	if camera:
		camera.current = not enabled
	if enabled and cockpit_camera_pivot:
		cockpit_camera_pivot.position = cockpit_base_pos
		cockpit_camera_pivot.rotation = Vector3(0.0, PI, 0.0)
	camera_mode_changed.emit(is_first_person)

func _setup_body_contact_points() -> void:
	body_contact_points.clear()
	if not stats.body_contact_points.is_empty():
		body_contact_points = stats.body_contact_points.duplicate()
		return

	if visual_root:
		var contact_group := visual_root.find_child("ContactPoints", true, false)
		if contact_group:
			for child in contact_group.get_children():
				if child is Marker3D:
					body_contact_points.append(child.position)
			if not body_contact_points.is_empty():
				return

	# Fallback parametrico sulle dimensioni definite in PlaneData
	body_contact_points = [
		Vector3(0.0, -0.75, 4.4),
		Vector3(0.0, -0.55, -stats.tail_distance - 0.5),
		Vector3(stats.wing_span * 0.5, 0.0, 2.5),
		Vector3(-stats.wing_span * 0.5, 0.0, 2.5)
	]

func _setup_engine_audio() -> void:
	if not stats.has_engine or not ThrustModels.has_propulsion(stats.thrust_model):
		return
	if stats.engine_audio_scene:
		prop_audio = stats.engine_audio_scene.instantiate()
	else:
		prop_audio = PropellerAudioScript.new()
	if prop_audio:
		add_child(prop_audio)

func _setup_foley_audio() -> void:
	foley_audio = FlightFoleyAudioScript.new()
	add_child(foley_audio)

# Aggiorna in tempo reale tutte le superfici di controllo animate, l'elica/postbruciatori, le ruote e gli effetti particellari
func _update_aircraft_visuals(delta: float, forward_spd: float, aoa_deg: float, wheels_on_ground: int, braking: bool, afterburner_ratio: float = 0.0) -> void:
	# 1. Rotazione elica (minimo + spinta manetta + mulinetto aerodinamico in planata)
	if propeller_pivot:
		var prop_omega: float = 10.0 + (current_throttle * 58.0) + clamp(forward_spd * 0.35, 0.0, 14.0)
		propeller_pivot.rotation.z = fmod(propeller_pivot.rotation.z + prop_omega * delta, TAU)
		if prop_blur_mat:
			prop_blur_mat.albedo_color.a = clamp((current_throttle - 0.15) * 0.42, 0.05, 0.38)

	# 1b. Fiamme postbruciatore (per modelli jet con nodi Afterburner0 / Afterburner1)
	if not afterburner_nodes.is_empty():
		var ab_visible: bool = afterburner_ratio > 0.02
		var flicker: float = 1.0 + 0.08 * sin(buffet_time * 3.1)
		for ab in afterburner_nodes:
			ab.visible = ab_visible
			if ab_visible:
				var xy_scale: float = lerp(0.55, 1.05, afterburner_ratio)
				var z_scale: float = lerp(0.35, 1.35, afterburner_ratio) * flicker
				ab.scale = Vector3(xy_scale, xy_scale, z_scale)

	# 2. Deflessione Flap (entrambi scendono verso il basso quando estesi)
	var flap_angle: float = -current_flap * deg_to_rad(38.0)
	if left_flap_pivot:
		left_flap_pivot.rotation.x = flap_angle
	if right_flap_pivot:
		right_flap_pivot.rotation.x = flap_angle

	# 3. Deflessione Alettoni (opposti tra ala sinistra e destra)
	var ail_angle: float = current_roll_input * deg_to_rad(26.0)
	if left_aileron_pivot:
		left_aileron_pivot.rotation.x = ail_angle
	if right_aileron_pivot:
		right_aileron_pivot.rotation.x = -ail_angle

	# 4. Deflessione Equilibratore (sale in cabrata, scende in picchiata) e Timoni + Sterzo Ruotino
	if elevator_pivot:
		elevator_pivot.rotation.x = current_pitch_input * deg_to_rad(28.0)
	var rudder_angle: float = -current_rudder_input * deg_to_rad(30.0)
	for r_piv in rudder_pivots:
		r_piv.rotation.y = rudder_angle
	if wheel_visuals.size() >= 3 and wheel_visuals[2]:
		var steer_vis_sign: float = -1.0 if stats.aux_gear_z < 0.0 else 1.0
		wheel_visuals[2].rotation.y = current_rudder_input * steer_vis_sign * deg_to_rad(28.0)

	# 5. Animazione carrello retraibile + rotazione delle ruote sul proprio asse X
	if visual_root and visual_root.has_method("set_gear_state"):
		visual_root.set_gear_state(current_gear)

	for i in range(wheel_spin_nodes.size()):
		if wheel_spin_nodes[i] == null:
			continue
		var is_wheel_retractable: bool = stats.has_retractable_gear and (i < 2 or stats.retractable_aux_gear)
		if is_wheel_retractable and current_gear < 0.1:
			continue
		var w_rad: float = 0.22 if i == 2 else 0.36
		var spin_rate: float = (forward_spd / w_rad) if wheel_was_grounded[i] else (forward_spd * 0.2)
		if braking and wheel_was_grounded[i]:
			spin_rate *= 0.15 # Le ruote quasi si bloccano quando inchiodi!
		wheel_spin_nodes[i].rotation.x = fmod(wheel_spin_nodes[i].rotation.x + spin_rate * delta, TAU)

	# 6. Scie di condensazione sulle punte alari ad alto AoA o in virata stretta
	var show_trails: bool = (wheels_on_ground == 0 and forward_spd > 15.0 and (abs(aoa_deg) > 8.5 or abs(angular_vel_local.x) > 0.35))
	for trail in wingtip_trails:
		trail.emitting = show_trails

	# 7. Comandi e strumenti 3D del cockpit (cloche, manetta, lancette)
	if cockpit_stick_pivot:
		cockpit_stick_pivot.rotation.x = -current_pitch_input * deg_to_rad(18.0)
		cockpit_stick_pivot.rotation.z = -current_roll_input * deg_to_rad(18.0)
	if cockpit_throttle_pivot:
		cockpit_throttle_pivot.rotation.x = lerp(deg_to_rad(-28.0), deg_to_rad(28.0), current_throttle)
	if cockpit_asi_needle:
		var max_kmh: float = max(140.0, stats.cruise_speed * 3.6 * 1.7)
		var spd_ratio: float = clamp((forward_spd * 3.6) / max_kmh, 0.0, 1.0)
		cockpit_asi_needle.rotation.z = deg_to_rad(-135.0 + spd_ratio * 270.0)
	if cockpit_alt_needle:
		var alt_turns: float = fmod(max(0.0, global_position.y) / 1000.0, 1.0)
		cockpit_alt_needle.rotation.z = alt_turns * TAU
	if cockpit_rpm_needle:
		cockpit_rpm_needle.rotation.z = deg_to_rad(-120.0 + current_throttle * 240.0)
	if cockpit_att_ball:
		var pitch_rad: float = asin(clamp(global_transform.basis.z.y, -1.0, 1.0))
		var roll_rad: float = atan2(global_transform.basis.x.y, global_transform.basis.y.y)
		cockpit_att_ball.rotation.x = clamp(-pitch_rad, deg_to_rad(-45.0), deg_to_rad(45.0))
		cockpit_att_ball.rotation.z = -roll_rad

func _get_wheel_positions() -> Array[Vector3]:
	return [
		Vector3(stats.main_gear_x, stats.main_gear_y, stats.main_gear_z),  # Ruota Principale Sinistra
		Vector3(-stats.main_gear_x, stats.main_gear_y, stats.main_gear_z), # Ruota Principale Destra
		Vector3(0.0, stats.aux_gear_y, stats.aux_gear_z)                   # Ruotino di Coda (Piper) o Muso (Triciclo)
	]

# Applica curva di precisione esponenziale a un asse analogico (0, -1 e +1 restano invariati per la tastiera)
func _apply_input_curve(raw: float) -> float:
	if is_zero_approx(raw):
		return 0.0
	return sign(raw) * pow(clamp(abs(raw), 0.0, 1.0), max(0.5, stats.joy_sensitivity_curve))

# Valuta l'efficienza di portanza (1.0 = flusso attaccato, 0.0 = stallo completo) dato |AoA| in radianti
func _eval_stall_eta(aoa_abs_rad: float, stall_deg: float, transition_deg: float) -> float:
	var stall_rad: float = deg_to_rad(max(4.0, stall_deg))
	if aoa_abs_rad <= stall_rad:
		return 1.0
	var width_rad: float = max(0.01, deg_to_rad(transition_deg))
	var excess: float = (aoa_abs_rad - stall_rad) / width_rad
	return exp(-(excess * excess))

# Calcola portanza (perpendicolare a v) e resistenza indotta + di profilo/stallo (parallela a -v) di una superficie portante
func _compute_surface_aero(
	v_surf: Vector3,
	span_axis: Vector3,
	geom_incidence_rad: float,
	camber_rad: float,
	k_lift: float,
	aspect_ratio: float,
	oswald_e: float,
	stall_angle_deg: float,
	stall_transition_deg: float,
	stall_drag_factor: float,
	extra_drag_cd: float,
	ge_lift_mult: float = 1.0,
	ge_drag_mult: float = 1.0
) -> Dictionary:
	# Velocità proiettata nel piano del profilo aerodinamico (perpendicolare all'asse di apertura)
	var v_plane: Vector3 = v_surf - span_axis * v_surf.dot(span_axis)
	var v_sq: float = v_plane.length_squared()
	if v_sq < 0.01:
		return {"force": Vector3.ZERO, "eta": 1.0, "aoa_deg": 0.0}
	var v_len: float = sqrt(v_sq)
	var v_dir: Vector3 = v_plane / v_len

	# Base ortonormale della corda nel piano del profilo (rotazione esatta attorno a span_axis)
	var fwd_0 := Vector3(0.0, 0.0, 1.0)
	var up_0: Vector3 = fwd_0.cross(span_axis).normalized()
	var chord_fwd: Vector3 = fwd_0 * cos(geom_incidence_rad) + up_0 * sin(geom_incidence_rad)
	var chord_normal: Vector3 = up_0 * cos(geom_incidence_rad) - fwd_0 * sin(geom_incidence_rad)

	# Angolo d'attacco geometrico (gestisce correttamente tutti i quadranti, incluso volo rovescio/caduta)
	var aoa_geom_rad: float = atan2(-v_dir.dot(chord_normal), v_dir.dot(chord_fwd))
	var eta: float = _eval_stall_eta(abs(aoa_geom_rad), stall_angle_deg, stall_transition_deg)

	# Portanza: flusso attaccato (sin(aoa_eff)) raccordato al modello lastra piana post-stallo (sin(2*aoa) / 2pi -> 0 a 90°)
	var aoa_eff_rad: float = aoa_geom_rad + camber_rad
	var post_stall_coeff: float = sin(2.0 * aoa_geom_rad) / TAU
	var lift_coeff: float = lerp(post_stall_coeff, sin(aoa_eff_rad), eta)
	var lift_dir: Vector3 = v_dir.cross(span_axis).normalized()
	var lift_mag: float = k_lift * ge_lift_mult * v_sq * lift_coeff
	var lift_force: Vector3 = lift_dir * lift_mag

	# Resistenza indotta fisica: D_i = |L| * |C_L| / (pi * e * AR) * fattore effetto suolo
	var cl_est: float = TAU * lift_coeff * ge_lift_mult
	var inv_pi_e_ar: float = 1.0 / max(0.5, PI * max(0.3, oswald_e) * max(1.0, aspect_ratio))
	var induced_drag_mag: float = abs(lift_mag) * abs(cl_est) * inv_pi_e_ar * ge_drag_mult

	# Resistenza turbolenta di stallo + resistenza di profilo extra (flap)
	var extra_drag_mag: float = (stall_drag_factor * (1.0 - eta) + extra_drag_cd) * v_sq
	var drag_force: Vector3 = -v_dir * (induced_drag_mag + extra_drag_mag)

	return {
		"force": lift_force + drag_force,
		"eta": eta,
		"aoa_deg": rad_to_deg(aoa_geom_rad)
	}

# Misura posizione, altezza e normale del suolo esattamente sotto un punto globale tramite Raycast 3D
func _get_ground_info_below(world_pt: Vector3) -> Dictionary:
	var space_state := get_world_3d().direct_space_state
	if space_state:
		var query := PhysicsRayQueryParameters3D.create(
			world_pt + Vector3(0.0, 3.0, 0.0),
			world_pt + Vector3(0.0, -50.0, 0.0)
		)
		query.exclude = [get_rid()]
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			return {"pos": hit["position"], "y": hit["position"].y, "normal": hit["normal"].normalized()}
	return {"pos": Vector3(world_pt.x, 0.5, world_pt.z), "y": 0.5, "normal": Vector3.UP}

func _get_ground_y_below(world_pt: Vector3) -> float:
	return _get_ground_info_below(world_pt)["y"]

# Massa totale attuale (a vuoto + carburante) e rapporto rispetto alla massa di riferimento (50% serbatoio)
func get_current_mass_kg() -> float:
	return max(1.0, stats.empty_mass_kg + current_fuel * stats.fuel_density_kg_per_l)

func get_mass_ratio() -> float:
	var ref_mass: float = max(1.0, stats.empty_mass_kg + 0.5 * stats.max_fuel * stats.fuel_density_kg_per_l)
	return get_current_mass_kg() / ref_mass

func _physics_process(delta: float) -> void:
	if not stats:
		return

	var pads: Array[int] = Input.get_connected_joypads()
	var has_pad: bool = pads.size() > 0
	var pad_id: int = pads[0] if has_pad else 0

	# =========================================================================
	# 1. INPUT PILOTA VIA INPUTMAP (vedi Project Settings -> Input Map)
	# =========================================================================
	var throttle_delta: float = Input.get_axis("throttle_down", "throttle_up")
	var brake_input: float = 1.0 if (Input.is_action_pressed("brake") or (throttle_delta < -0.1 and current_throttle <= 0.02)) else 0.0

	current_throttle = clamp(current_throttle + throttle_delta * stats.throttle_rate * delta, 0.0, 1.0)
	var brake_speed: float = 1.8 if brake_input > current_brake else 4.0
	current_brake = move_toward(current_brake, brake_input, brake_speed * delta)

	# =========================================================================
	# GESTIONE CARBURANTE E SPINTA (delegata a ThrustModels)
	# =========================================================================
	var engine_enabled: bool = stats.has_engine and ThrustModels.has_propulsion(stats.thrust_model)
	if engine_enabled:
		if is_refueling and velocity.length() < 2.0:
			current_fuel = min(stats.max_fuel, current_fuel + stats.refuel_rate * delta)
		elif current_fuel > 0.0:
			var consumption: float = ThrustModels.compute_fuel_consumption(stats.thrust_model, current_throttle, stats)
			current_fuel = max(0.0, current_fuel - consumption * delta)

	var has_fuel: bool = (current_fuel > 0.001)
	var forward_speed: float = max(0.0, velocity.dot(global_transform.basis.z))
	var engine_active: bool = engine_enabled and has_fuel
	var engine_thrust: float = ThrustModels.compute_thrust(stats.thrust_model, current_throttle, forward_speed, stats) if engine_active else 0.0
	var afterburner_ratio: float = ThrustModels.get_afterburner_ratio(stats.thrust_model, current_throttle, stats) if engine_active else 0.0

	# Controllo Flap, Carrello, Beccheggio, Rollio e Timone/Sterzo
	var flap_delta: float = Input.get_axis("flaps_retract", "flaps_extend")
	current_flap = clamp(current_flap + flap_delta * stats.flap_speed * delta, 0.0, 1.0)

	var target_gear: float = 1.0 if (not stats.has_retractable_gear or gear_deployed) else 0.0
	var prev_gear: float = current_gear
	current_gear = move_toward(current_gear, target_gear, stats.gear_retract_speed * delta)
	if current_gear != prev_gear:
		gear_state_changed.emit(gear_deployed, current_gear)
		if (current_gear == 0.0 or current_gear == 1.0) and foley_audio and foley_audio.has_method("play_gear_lock"):
			foley_audio.play_gear_lock(current_gear > 0.5)

	var target_pitch_in: float = _apply_input_curve(Input.get_axis("pitch_down", "pitch_up"))
	if stats.invert_joy_pitch:
		target_pitch_in = -target_pitch_in
	var target_roll_in: float = _apply_input_curve(Input.get_axis("roll_right", "roll_left"))
	var target_rudder_in: float = Input.get_axis("rudder_right", "rudder_left")

	current_pitch_input = move_toward(current_pitch_input, target_pitch_in, stats.control_smoothness * delta)
	current_roll_input = move_toward(current_roll_input, target_roll_in, stats.control_smoothness * delta)
	current_rudder_input = move_toward(current_rudder_input, target_rudder_in, stats.control_smoothness * delta)

	# =========================================================================
	# 2. MODELLO FISICO 6-DOF A 4 SUPERFICI (Lift ⊥ v, Drag indotto ∥ -v, Stallo & Effetto Suolo)
	# =========================================================================
	var inv_basis: Basis = global_transform.basis.inverse()
	var v_loc: Vector3 = inv_basis * velocity

	var gamma: float = deg_to_rad(stats.dihedral_deg)
	var alpha0: float = deg_to_rad(stats.incidence_deg)
	var wing_ar: float = max(2.0, stats.aspect_ratio)
	var wing_e: float = clamp(stats.oswald_efficiency, 0.4, 1.0)

	# Altezza dal suolo (AGL) al centro per HUD/sicurezza pancia
	var ground_y_center: float = _get_ground_y_below(global_position)
	var agl: float = max(0.0, global_position.y - ground_y_center)

	# Calibrazione automatica di k_wing: a cruise_speed la portanza verticale delle 2 semiali pareggia il peso
	# Coda e deriva usano un riferimento fisso (5°) così non cambiano autorità al variare di incidence_deg o dihedral_deg
	var cruise_sq: float = max(1.0, stats.cruise_speed * stats.cruise_speed)
	var k_wing: float = stats.gravity / max(0.001, 2.0 * cruise_sq * sin(alpha0) * cos(gamma))
	var k_ref: float = stats.gravity / max(0.001, 2.0 * cruise_sq * sin(deg_to_rad(5.0)))
	var k_tail_y: float = k_ref * stats.tail_efficiency
	var k_fin_x: float = k_ref * stats.fin_efficiency

	# Riduzione progressiva dell'autorità dei comandi sopra cruise_speed (CAS / Fly-by-Wire leggero per jet)
	var control_auth: float = 1.0
	if stats.high_speed_control_scale > 0.0 and forward_speed > stats.cruise_speed:
		var over_ratio: float = forward_speed / max(1.0, stats.cruise_speed)
		control_auth = 1.0 / (1.0 + stats.high_speed_control_scale * (over_ratio * over_ratio - 1.0))

	# Alettoni (opposti) + Flap (simmetrici: aumentano curvatura, riducono leggermente l'angolo critico e arretrano il CP)
	var aileron_rad: float = -current_roll_input * deg_to_rad(stats.aileron_max_deg) * control_auth
	var flap_rad: float = current_flap * deg_to_rad(stats.flap_max_deg)
	var eff_wing_stall_deg: float = max(5.0, stats.stall_angle_deg - 2.5 * current_flap)
	var flap_cd: float = stats.flap_drag_factor * current_flap
	var wing_cp_z: float = -stats.flap_cp_shift * current_flap

	# Centri aerodinamici delle 2 semiali (~44% della semiapertura = 0.22 * wing_span)
	var span_safe: float = max(1.0, stats.wing_span)
	var r_L := Vector3(stats.wing_span * 0.22, stats.wing_height, wing_cp_z)
	var r_R := Vector3(-stats.wing_span * 0.22, stats.wing_height, wing_cp_z)

	# Effetto suolo separato per semiala (Wieselsberger: riduce resistenza indotta e aumenta la portanza vicino al suolo)
	var w_L_glob: Vector3 = global_position + (global_transform.basis * r_L)
	var agl_L: float = max(0.0, w_L_glob.y - _get_ground_y_below(w_L_glob))
	var hb_L: float = agl_L / span_safe
	var ge_lift_L: float = 1.0 + stats.ground_effect_boost * pow(clamp(1.0 - hb_L, 0.0, 1.0), 2.0)
	var wies_L: float = 16.0 * hb_L
	var ge_drag_L: float = clamp((wies_L * wies_L) / (1.0 + wies_L * wies_L), 0.15, 1.0)

	var w_R_glob: Vector3 = global_position + (global_transform.basis * r_R)
	var agl_R: float = max(0.0, w_R_glob.y - _get_ground_y_below(w_R_glob))
	var hb_R: float = agl_R / span_safe
	var ge_lift_R: float = 1.0 + stats.ground_effect_boost * pow(clamp(1.0 - hb_R, 0.0, 1.0), 2.0)
	var wies_R: float = 16.0 * hb_R
	var ge_drag_R: float = clamp((wies_R * wies_R) / (1.0 + wies_R * wies_R), 0.15, 1.0)

	# --- A) ALA SINISTRA (+X) con diedro, flap, effetto suolo e stallo ---
	var v_L: Vector3 = v_loc + angular_vel_local.cross(r_L)
	var span_L := Vector3(cos(gamma), sin(gamma), 0.0)
	var aero_L: Dictionary = _compute_surface_aero(
		v_L, span_L, alpha0 + aileron_rad, flap_rad,
		k_wing, wing_ar, wing_e,
		eff_wing_stall_deg, stats.stall_transition_deg, stats.stall_drag_factor, flap_cd,
		ge_lift_L, ge_drag_L
	)
	var F_left_total: Vector3 = aero_L["force"]
	var eta_L: float = aero_L["eta"]

	# --- B) ALA DESTRA (-X) con diedro, flap, effetto suolo e stallo ---
	var v_R: Vector3 = v_loc + angular_vel_local.cross(r_R)
	var span_R := Vector3(cos(gamma), -sin(gamma), 0.0)
	var aero_R: Dictionary = _compute_surface_aero(
		v_R, span_R, alpha0 - aileron_rad, flap_rad,
		k_wing, wing_ar, wing_e,
		eff_wing_stall_deg, stats.stall_transition_deg, stats.stall_drag_factor, flap_cd,
		ge_lift_R, ge_drag_R
	)
	var F_right_total: Vector3 = aero_R["force"]
	var eta_R: float = aero_R["eta"]

	# --- C) EQUILIBRATORE POSTERIORE DI CODA (-Z) con proprio modello di stallo ---
	var r_T := Vector3(0.0, 0.0, -stats.tail_distance)
	var v_T: Vector3 = v_loc + angular_vel_local.cross(r_T)
	var elev_rad: float = -current_pitch_input * deg_to_rad(stats.elevator_max_deg) * control_auth
	var aero_T: Dictionary = _compute_surface_aero(
		v_T, Vector3(1.0, 0.0, 0.0), elev_rad, 0.0,
		k_tail_y, 4.0, 0.80,
		stats.stall_angle_deg + 2.0, stats.stall_transition_deg, stats.stall_drag_factor * 0.4, 0.0
	)
	var F_T: Vector3 = aero_T["force"]

	# --- D) DERIVA VERTICALE + TIMONE DI DIREZIONE (RUDDER L2/R2) (-Z) con proprio modello di stallo ---
	var r_F := Vector3(0.0, 0.2, -stats.tail_distance)
	var v_F: Vector3 = v_loc + angular_vel_local.cross(r_F)
	var rudder_rad: float = -current_rudder_input * deg_to_rad(stats.rudder_max_deg) * control_auth
	var aero_F: Dictionary = _compute_surface_aero(
		v_F, Vector3(0.0, -1.0, 0.0), rudder_rad, 0.0,
		k_fin_x, 2.5, 0.75,
		stats.stall_angle_deg + 3.0, stats.stall_transition_deg, stats.stall_drag_factor * 0.3, 0.0
	)
	var F_F: Vector3 = aero_F["force"]

	# =========================================================================
	# 3 & 4. CARRELLO D'ATTERRAGGIO, CONTATTI STRUTTURALI E INTEGRAZIONE (Sub-stepping 4x)
	# =========================================================================
	const PHYSICS_SUBSTEPS: int = 4
	var sub_dt: float = delta / float(PHYSICS_SUBSTEPS)

	# Forze e momenti aerodinamici + spinta/resistenza fusoliera costanti nel frame
	var F_aero_local: Vector3 = F_left_total + F_right_total + F_T + F_F
	var tau_aero_local: Vector3 = r_L.cross(F_left_total) + r_R.cross(F_right_total) + r_T.cross(F_T) + r_F.cross(F_F)
	var thrust_local := Vector3(0.0, 0.0, engine_thrust)
	var cl_cruise: float = TAU * sin(alpha0)
	var induced_cruise_drag: float = (stats.gravity / max(0.2, cos(gamma))) * (cl_cruise / max(0.5, PI * wing_e * wing_ar))
	var parasite_cd: float = max(0.00015, (stats.cruise_thrust - induced_cruise_drag) / cruise_sq)
	if stats.has_retractable_gear:
		parasite_cd += stats.gear_drag_factor * current_gear
	var drag_local: Vector3 = -v_loc * (parasite_cd * v_loc.length())
	var F_flight_local: Vector3 = F_aero_local + thrust_local + drag_local

	var mass_ratio: float = get_mass_ratio()
	var inertia_vec := Vector3(
		max(0.1, stats.inertia_pitch) * mass_ratio,
		max(0.1, stats.inertia_yaw) * mass_ratio,
		max(0.1, stats.inertia_roll) * mass_ratio
	)

	impact_warning_timer = max(0.0, impact_warning_timer - delta)
	camera_impact_jolt = move_toward(camera_impact_jolt, 0.0, 3.5 * delta)

	# Campionamento raycast terreno una sola volta per frame (usato dai 4 sotto-passi)
	var wheel_positions: Array[Vector3] = _get_wheel_positions()
	var wheel_gnd_cache: Array[Dictionary] = []
	for i in range(wheel_positions.size()):
		var w_glob_init: Vector3 = global_position + (global_transform.basis * wheel_positions[i])
		wheel_gnd_cache.append(_get_ground_info_below(w_glob_init))

	var body_points: Array[Vector3] = body_contact_points
	var bp_gnd_cache: Array[float] = []
	for bp_idx in range(body_points.size()):
		var bp_glob_init: Vector3 = global_position + (global_transform.basis * body_points[bp_idx])
		bp_gnd_cache.append(_get_ground_y_below(bp_glob_init))

	var wheels_on_ground: int = 0
	var wheel_smoke_active: Array[bool] = [false, false, false]
	var peak_strut_vel: float = 0.0
	var max_gear_load: float = 0.0

	for step_idx in range(PHYSICS_SUBSTEPS):
		var is_last_step: bool = (step_idx == PHYSICS_SUBSTEPS - 1)
		inv_basis = global_transform.basis.inverse()
		v_loc = inv_basis * velocity

		var F_gear_global := Vector3.ZERO
		var tau_gear_local := Vector3.ZERO
		wheels_on_ground = 0

		for i in range(wheel_positions.size()):
			var is_wheel_retractable: bool = stats.has_retractable_gear and (i < 2 or stats.retractable_aux_gear)
			if is_wheel_retractable and current_gear < 0.85:
				wheel_was_grounded[i] = false
				if is_last_step and i < wheel_visuals.size() and wheel_visuals[i] and i < wheel_rest_pos.size():
					wheel_visuals[i].position.y = wheel_rest_pos[i].y
				continue

			var w_loc: Vector3 = wheel_positions[i]
			var w_glob: Vector3 = global_position + (global_transform.basis * w_loc)
			var gnd_info: Dictionary = wheel_gnd_cache[i]
			var w_ground_pos: Vector3 = gnd_info["pos"]
			var w_ground_normal: Vector3 = gnd_info["normal"]
			var penetration: float = (w_ground_pos - w_glob).dot(w_ground_normal)
			var is_aux: bool = (i == 2)

			if is_last_step and i < wheel_visuals.size() and wheel_visuals[i] and i < wheel_rest_pos.size():
				var vis_comp: float = clamp(penetration, 0.0, stats.suspension_travel)
				wheel_visuals[i].position.y = wheel_rest_pos[i].y + vis_comp

			if penetration > 0.0:
				wheels_on_ground += 1
				var v_w_loc: Vector3 = v_loc + angular_vel_local.cross(w_loc)
				var v_w_glob: Vector3 = global_transform.basis * v_w_loc
				var v_n: float = v_w_glob.dot(w_ground_normal)
				var sink_speed: float = -v_n

				# Rileva l'istante di contatto (Touchdown) per calcolare la durezza dell'impatto e lo scrub dello pneumatico
				var spinup_scrub: float = 0.0
				if not wheel_was_grounded[i] and sink_speed > 0.35:
					last_touchdown_vy = sink_speed
					spinup_scrub = clamp(sink_speed * 0.25, 0.0, 1.2)
					if foley_audio:
						foley_audio.play_touchdown(sink_speed, Vector2(v_w_glob.x, v_w_glob.z).length(), is_aux)
					if sink_speed > 2.2:
						var jolt: float = clamp((sink_speed - 1.5) * 0.35, 0.2, 1.8)
						camera_impact_jolt = max(camera_impact_jolt, jolt)
						if has_pad:
							Input.start_joy_vibration(pad_id, clamp(jolt, 0.2, 1.0), clamp(jolt * 0.8, 0.2, 1.0), 0.22)
						if sink_speed > 3.2:
							impact_warning_text = "⚠️ ATTERRAGGIO DURO (V/S: -%.1f m/s) - RIMBALZO!" % sink_speed
							impact_warning_timer = 3.0

				wheel_was_grounded[i] = true

				# 1) Forza elastica della molla + Finecorsa meccanico (Bottom-Out) lungo la normale del terreno
				var normal_stroke: float = min(penetration, stats.suspension_travel)
				var bottom_out_excess: float = max(0.0, penetration - stats.suspension_travel)
				var f_spring: float = stats.suspension_stiffness * normal_stroke
				if bottom_out_excess > 0.0:
					f_spring += stats.suspension_stiffness * stats.bottom_out_multiplier * bottom_out_excess
					if foley_audio:
						foley_audio.play_suspension_bottom_out(bottom_out_excess)
					camera_impact_jolt = max(camera_impact_jolt, clamp(bottom_out_excess * 5.0, 0.3, 1.8))
					impact_warning_text = "💥 FINECORSA SOSPENSIONE! IMPATTO VIOLENTO!"
					impact_warning_timer = 3.0

				# 2) Smorzatore asimmetrico lungo la normale del terreno
				var f_damper: float = 0.0
				if v_n < 0.0:
					var engage: float = clamp(penetration / 0.10, 0.15, 1.0)
					f_damper = -stats.suspension_damping * engage * v_n
				else:
					f_damper = -stats.suspension_damping * stats.suspension_rebound_ratio * v_n

				var f_up: float = max(0.0, f_spring + f_damper)
				if abs(v_n) > abs(peak_strut_vel):
					peak_strut_vel = v_n
				max_gear_load = max(max_gear_load, f_up)
				var f_normal_glob: Vector3 = w_ground_normal * f_up

				# 3) Attrito pneumatico nel piano tangente al suolo, proporzionale al carico normale f_up (Coulomb)
				var v_tan_glob: Vector3 = v_w_glob - w_ground_normal * v_n
				var wheel_fwd_glob: Vector3 = global_transform.basis.z - w_ground_normal * global_transform.basis.z.dot(w_ground_normal)
				if wheel_fwd_glob.length_squared() < 0.0001:
					wheel_fwd_glob = global_transform.basis.z
				wheel_fwd_glob = wheel_fwd_glob.normalized()

				# Sterzo fisico: ruota solo il ruotino ausiliario (i == 2) quando effettivamente a contatto col suolo
				if is_aux:
					var steer_sign: float = -1.0 if stats.aux_gear_z < 0.0 else 1.0
					var max_steer_rad: float = deg_to_rad(clamp(12.0 * stats.ground_steer_power, 8.0, 32.0)) / (1.0 + abs(v_loc.z) * 0.12)
					var steer_angle: float = current_rudder_input * steer_sign * max_steer_rad
					wheel_fwd_glob = wheel_fwd_glob.rotated(w_ground_normal, steer_angle).normalized()

				var wheel_lat_glob: Vector3 = w_ground_normal.cross(wheel_fwd_glob).normalized()
				var v_lon: float = v_tan_glob.dot(wheel_fwd_glob)
				var v_lat: float = v_tan_glob.dot(wheel_lat_glob)

				var mu_lat: float = 0.65 if is_aux else 0.85
				var load_scale: float = f_up / max(1.0, stats.gravity)
				var f_lat_mag: float = clamp(-v_lat * stats.wheel_lateral_grip * load_scale, -mu_lat * f_up, mu_lat * f_up)

				var f_roll_mag: float = -clamp(v_lon * 2.0, -1.0, 1.0) * 0.015 * f_up
				var f_brake_mag: float = 0.0
				if not is_aux:
					var mu_brake: float = 0.34 * (stats.wheel_brake_power / 1.6)
					f_brake_mag = -clamp(v_lon * 1.5, -1.0, 1.0) * current_brake * mu_brake * f_up
				var f_lon_mag: float = f_roll_mag + f_brake_mag

				# Cerchio di aderenza (Coulomb): limita la forza tangenziale totale a mu_lat * f_up
				var max_tan_force: float = mu_lat * f_up
				var tan_mag: float = sqrt(f_lat_mag * f_lat_mag + f_lon_mag * f_lon_mag)
				if tan_mag > max_tan_force and tan_mag > 0.0001:
					var scale_c: float = max_tan_force / tan_mag
					f_lat_mag *= scale_c
					f_lon_mag *= scale_c

				if (spinup_scrub > 0.05 and abs(v_lon) > 8.0) or (current_brake > 0.6 and abs(v_lon) > 10.0) or (abs(v_lat) > 3.0):
					wheel_smoke_active[i] = true

				var f_tire_glob: Vector3 = wheel_lat_glob * f_lat_mag + wheel_fwd_glob * f_lon_mag
				var f_wheel_glob: Vector3 = f_normal_glob + f_tire_glob
				F_gear_global += f_wheel_glob

				# 4) Momento torcente completo (normale + laterale + frenata) rispetto al baricentro
				var f_wheel_loc: Vector3 = inv_basis * f_wheel_glob
				tau_gear_local += w_loc.cross(f_wheel_loc)
			else:
				wheel_was_grounded[i] = false

		# --- CONTATTI STRUTTURALI (Solo per urti catastrofici reali: ribaltamento completo o ali spezzate) ---
		var has_structural_contact: bool = false
		for bp_idx in range(body_points.size()):
			var bp_loc: Vector3 = body_points[bp_idx]
			var bp_glob: Vector3 = global_position + (global_transform.basis * bp_loc)
			var bp_pen: float = bp_gnd_cache[bp_idx] - bp_glob.y
			if bp_pen > 0.0:
				has_structural_contact = true
				if foley_audio:
					foley_audio.play_structural_impact(bp_pen)
				var v_bp_loc: Vector3 = v_loc + angular_vel_local.cross(bp_loc)
				var v_bp_glob: Vector3 = global_transform.basis * v_bp_loc
				# Risposta fortemente smorzata in estensione: impedisce all'aereo di rimbalzare a molla verso l'alto
				var f_struct_up: float = max(0.0, 32.0 * bp_pen - 10.0 * v_bp_glob.y)
				var f_scrape_loc: Vector3 = -v_bp_loc * 0.8 # Attrito che dissipa l'energia dell'urto
				F_gear_global += Vector3(0.0, f_struct_up, 0.0) + (global_transform.basis * f_scrape_loc)
				var f_struct_loc: Vector3 = (inv_basis * Vector3(0.0, f_struct_up, 0.0)) + f_scrape_loc
				tau_gear_local += bp_loc.cross(f_struct_loc)
				camera_impact_jolt = max(camera_impact_jolt, 0.4)
				if has_pad and bp_pen > 0.06:
					Input.start_joy_vibration(pad_id, 0.6, 0.6, 0.15)
				impact_warning_text = "💥 URTO STRUTTURALE: MUSO/ELICA A TERRA!" if bp_idx == 0 else "💥 URTO STRUTTURALE: ALA/CODA A TERRA!"
				impact_warning_timer = 2.0

		# Accelerazione lineare totale nel mondo (a = F / m_attuale + g)
		var F_non_grav_global: Vector3 = (global_transform.basis * F_flight_local) + F_gear_global
		var accel_global: Vector3 = (F_non_grav_global / mass_ratio) + Vector3(0.0, -stats.gravity, 0.0)
		velocity += accel_global * sub_dt
		if wheels_on_ground >= 2 and current_brake > 0.4 and velocity.length() < 0.35:
			velocity = Vector3.ZERO
		global_position += velocity * sub_dt

		# Sicurezza pancia fusoliera (senza tagliare la velocità orizzontale)
		if global_position.y < ground_y_center + 0.35:
			global_position.y = ground_y_center + 0.35
			if velocity.y < 0.0:
				velocity.y = -velocity.y * 0.35

		# Equazione di Eulero completa per corpo rigido 3D (inerzie scalate con la massa attuale)
		var tau_local: Vector3 = tau_aero_local + tau_gear_local
		var I_omega := Vector3(
			inertia_vec.x * angular_vel_local.x,
			inertia_vec.y * angular_vel_local.y,
			inertia_vec.z * angular_vel_local.z
		)
		var net_tau: Vector3 = tau_local - angular_vel_local.cross(I_omega)
		var ang_acc := Vector3(
			net_tau.x / inertia_vec.x,
			net_tau.y / inertia_vec.y,
			net_tau.z / inertia_vec.z
		)
		angular_vel_local += ang_acc * sub_dt
		if has_structural_contact:
			# Applicato una sola volta per sotto-passo indipendentemente da quanti punti strutturali toccano
			angular_vel_local *= clamp(1.0 - 5.0 * sub_dt, 0.0, 1.0)

		var omega_global: Vector3 = global_transform.basis * angular_vel_local
		var rot_angle: float = omega_global.length() * sub_dt
		if rot_angle > 0.00001:
			global_transform.basis = global_transform.basis.rotated(omega_global.normalized(), rot_angle).orthonormalized()

	# Aggiorna emettitori fumo ruote e stato locale finale dopo il sub-stepping
	for i in range(min(wheel_smoke.size(), wheel_smoke_active.size())):
		if wheel_smoke[i]:
			wheel_smoke[i].emitting = wheel_smoke_active[i]
	v_loc = global_transform.basis.inverse() * velocity
	agl = max(0.0, global_position.y - ground_y_center)

	# =========================================================================
	# 5. TELECAMERA DINAMICA + VIBRAZIONE CONTROLLER + HUD DI VOLO
	# =========================================================================
	var wing_bank: float = global_transform.basis.x.y
	var stall_intensity: float = (1.0 - min(eta_L, eta_R)) if wheels_on_ground == 0 else 0.0
	var avg_aoa_deg: float = 0.5 * (aero_L["aoa_deg"] + aero_R["aoa_deg"])

	if has_pad and stall_intensity > 0.05:
		Input.start_joy_vibration(pad_id, clamp(stall_intensity * 0.6, 0.0, 1.0), clamp(stall_intensity * 0.3, 0.0, 1.0), 0.1)

	var look_input := Vector2(
		_apply_input_curve(Input.get_axis("camera_look_right", "camera_look_left")),
		_apply_input_curve(Input.get_axis("camera_look_up", "camera_look_down"))
	)

	_update_aircraft_visuals(delta, max(0.0, v_loc.z), avg_aoa_deg, wheels_on_ground, current_brake > 0.25, afterburner_ratio)
	if prop_audio and prop_audio.has_method("set_engine_state"):
		var audio_throttle: float = current_throttle if engine_active else 0.0
		prop_audio.set_engine_state(audio_throttle, max(0.0, v_loc.z))
		if prop_audio.has_method("set_afterburner"):
			prop_audio.set_afterburner(afterburner_ratio)
	if foley_audio:
		var airspeed_len: float = velocity.length()
		var slip_ratio: float = clamp(abs(v_loc.x) / max(5.0, airspeed_len), 0.0, 1.0)
		foley_audio.update_suspension(delta, peak_strut_vel, max_gear_load / max(1.0, stats.gravity))
		foley_audio.update_airflow(delta, airspeed_len, stats.cruise_speed, avg_aoa_deg, stall_intensity, slip_ratio, angular_vel_local.length())
	update_camera(delta, wing_bank, current_pitch_input, current_rudder_input, velocity.length(), stall_intensity, look_input)
	var altitude_msl: float = global_position.y
	var pitch_rad: float = asin(clamp(global_transform.basis.z.y, -1.0, 1.0))
	var roll_rad: float = atan2(global_transform.basis.x.y, global_transform.basis.y.y)
	telemetry_updated.emit(
		velocity.length(),
		stats.cruise_speed,
		altitude_msl,
		agl,
		velocity.y,
		current_throttle,
		current_flap,
		current_fuel / max(1.0, stats.max_fuel),
		is_refueling,
		pitch_rad,
		roll_rad,
		current_brake > 0.25,
		stall_intensity > 0.15
	)

func update_camera(delta: float, wing_bank: float, pitch_input: float, rudder_input: float, speed: float, stall_intensity: float, look_input: Vector2) -> void:
	if not stats:
		return

	var speed_ratio: float = clamp(speed / max(1.0, stats.cruise_speed), 0.5, 1.6)

	buffet_time += delta * 28.0
	var jolt_y: float = sin(buffet_time * 1.7) * camera_impact_jolt * 0.45
	var jolt_roll: float = cos(buffet_time * 2.1) * camera_impact_jolt * 0.12
	var buffet_y: float = (sin(buffet_time) * stall_intensity * stats.stall_buffet_strength) + jolt_y
	var buffet_roll: float = (cos(buffet_time * 1.3) * stall_intensity * (stats.stall_buffet_strength * 0.4)) + jolt_roll

	if is_first_person:
		if not cockpit_camera or not cockpit_camera_pivot:
			return
		var fp_fov: float = stats.cockpit_fov + clamp((speed_ratio - 0.85) * 6.0, 0.0, 7.0)
		cockpit_camera.fov = lerp(cockpit_camera.fov, fp_fov, 4.0 * delta)

		var max_yaw: float = deg_to_rad(stats.cockpit_max_yaw_deg)
		var max_up: float = deg_to_rad(stats.cockpit_max_pitch_up_deg)
		var max_down: float = deg_to_rad(stats.cockpit_max_pitch_down_deg)
		var target_yaw: float = PI + clamp(look_input.x * max_yaw, -max_yaw, max_yaw)
		var target_pitch: float = (-look_input.y * max_up) if look_input.y < 0.0 else (-look_input.y * max_down)
		target_pitch = clamp(target_pitch, -max_down, max_up)

		cockpit_camera_pivot.rotation.y = lerp(cockpit_camera_pivot.rotation.y, target_yaw, 8.0 * delta)
		cockpit_camera_pivot.rotation.x = lerp(cockpit_camera_pivot.rotation.x, target_pitch, 8.0 * delta)
		cockpit_camera_pivot.rotation.z = lerp(cockpit_camera_pivot.rotation.z, clamp(buffet_roll * 0.35, -0.05, 0.05), 10.0 * delta)

		var head_shake_y: float = clamp(buffet_y * 0.08, -0.035, 0.035)
		cockpit_camera_pivot.position = cockpit_camera_pivot.position.lerp(
			cockpit_base_pos + Vector3(0.0, head_shake_y, 0.0),
			14.0 * delta
		)
		return

	if not camera or not spring_arm:
		return

	var target_fov: float = lerp(stats.base_fov, stats.boost_fov, clamp((speed_ratio - 0.8) * 1.4, 0.0, 1.2))
	camera.fov = lerp(camera.fov, target_fov, 4.0 * delta)

	var target_roll_offset: float = (wing_bank * stats.horizon_stabilization) + buffet_roll
	spring_arm.rotation.z = lerp(spring_arm.rotation.z, target_roll_offset, 5.0 * delta)

	var max_look_rad: float = deg_to_rad(stats.camera_max_look_deg)

	var target_pitch_offset: float = clamp(
		(pitch_input * stats.pitch_stabilization) + (look_input.y * max_look_rad),
		-max_look_rad,
		max_look_rad
	)
	spring_arm.rotation.x = lerp(spring_arm.rotation.x, target_pitch_offset, 4.0 * delta)

	var target_yaw_offset: float = PI + clamp(
		(rudder_input * stats.yaw_stabilization) + (look_input.x * max_look_rad),
		-max_look_rad,
		max_look_rad
	)
	spring_arm.rotation.y = lerp(spring_arm.rotation.y, target_yaw_offset, 5.0 * delta)

	var target_y: float = original_spring_y + (pitch_input * 0.55) + buffet_y
	spring_arm.position.y = lerp(spring_arm.position.y, target_y, 6.0 * delta)

	var target_length: float = original_spring_length + ((speed_ratio - 1.0) * 2.2)
	spring_arm.spring_length = lerp(spring_arm.spring_length, target_length, 3.0 * delta)
