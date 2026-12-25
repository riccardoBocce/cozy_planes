class_name PlaneData
extends Resource

const ThrustModels := preload("res://aircraft/thrust_models.gd")

@export_group("Identità")
@export var plane_name: String = "Piper Cozy"
@export_multiline var description: String = "Modello 6-DOF con carrello biciclo stile Piper, sospensioni, effetto suolo e flap."

@export_group("Modello, Audio e Collisioni")
@export var visual_scene: PackedScene           # Scena 3D personalizzata opzionale (se vuota usa il Piper procedurale)
@export var has_engine: bool = true             # Disattiva motore, consumi e audio per alianti puri
@export var engine_audio_scene: PackedScene     # Scena audio motore opzionale con metodo set_engine_state(throttle, speed)
@export var body_contact_points: Array[Vector3] = [] # Punti strutturali locali (se vuoti usa ContactPoints o default)

@export_group("Geometria Aerodinamica")
@export var wing_span: float = 9.0          # Apertura alare (distanza tra ala sx e dx)
@export var wing_height: float = 0.5        # Altezza ali sopra il baricentro
@export var aspect_ratio: float = 6.8       # Allungamento alare (AR = b^2 / S, ~6.8 Piper, ~18 Aliante)
@export var oswald_efficiency: float = 0.80 # Fattore di efficienza di Oswald (e, ~0.75-0.85)
@export var dihedral_deg: float = 10.0      # Angolo diedro a 'V' delle ali (gradi, autolivellamento rollio)
@export var incidence_deg: float = 5.0      # Angolo di calettamento alare (portanza a volo orizzontale)
@export var tail_distance: float = 5.0      # Distanza della coda dietro al baricentro (metri)

@export_group("Flap ed Effetto Suolo")
@export var flap_max_deg: float = 6.5           # Aumento di curvatura/incidenza alare con flap al 100% (gradi)
@export var flap_drag_factor: float = 0.0012    # Resistenza aerodinamica aggiuntiva dei flap estesi (per semiala)
@export var flap_cp_shift: float = 0.25         # Arretramento del centro di pressione alare a flap 100% (m, genera momento picchiante)
@export var flap_speed: float = 0.7             # Velocità di estensione/retrazione dei flap
@export var ground_effect_boost: float = 0.22   # Aumento massimo di portanza (+22%) vicino al suolo

@export_group("Carrello d'Atterraggio (Personalizzabile)")
# Stile Piper (Taildragger): main_gear_z positivo (+1.4, davanti al baricentro) e aux_gear_z negativo (-4.6, ruotino in coda).
# Stile Triciclo (Cessna/Jet): basta impostare main_gear_z negativo (-0.8) e aux_gear_z positivo (+4.2, ruota sotto il muso)!
@export var main_gear_x: float = 1.6            # Distanza laterale delle 2 ruote principali dal centro (m)
@export var main_gear_y: float = -1.25          # Altezza delle 2 ruote principali sotto la fusoliera (m)
@export var main_gear_z: float = 1.4            # Posizione longitudinale ruote principali (+Z = verso il muso)
@export var aux_gear_y: float = -0.95           # Altezza terza ruota (più alta su un Piper così a terra il muso punta in su)
@export var aux_gear_z: float = -4.6            # Posizione longitudinale terza ruota (-4.6 = coda Piper, +4.2 = muso Triciclo)
@export var suspension_travel: float = 0.35     # Corsa massima della sospensione prima del finecorsa rigido (m)
@export var suspension_stiffness: float = 42.0  # Rigidità molle delle sospensioni (più alta = risposta più secca)
@export var suspension_damping: float = 4.5     # Smorzamento in compressione dell'ammortizzatore
@export var suspension_rebound_ratio: float = 1.8 # Rapporto di smorzamento in estensione (>1.0 come negli oleopneumatici reali, assorbe l'energia e previene rimbalzi)
@export var bottom_out_multiplier: float = 4.5  # Moltiplicatore d'urto quando la sospensione arriva a finecorsa
@export var wheel_lateral_grip: float = 8.5     # Tenuta laterale pneumatici (impedisce di pattinare di traverso)
@export var wheel_brake_power: float = 1.6      # Decelerazione freni sulle 2 ruote principali (m/s² per ruota)
@export var ground_steer_power: float = 2.2     # Sensibilità dello sterzo del ruotino a terra con L2/R2
@export var has_retractable_gear: bool = false  # Abilita carrello retraibile (tasto G / toggle_gear)
@export var retractable_aux_gear: bool = false  # True se anche la terza ruota (muso/coda) si ritrae
@export var gear_retract_speed: float = 0.25    # Velocità corsa carrello 0..1 al secondo (0.25 = 4s idraulico)
@export var gear_drag_factor: float = 0.0005    # Drag parassita aggiuntivo a carrello esteso

@export_group("Stallo Aerodinamico")
@export var stall_angle_deg: float = 15.0       # Angolo d'attacco critico oltre cui il flusso si stacca
@export var stall_transition_deg: float = 4.0   # Rapidità della perdita di portanza oltre l'angolo critico
@export var stall_drag_factor: float = 0.05     # Resistenza turbolenta aggiuntiva quando l'ala è in stallo
@export var stall_buffet_strength: float = 0.10 # Vibrazione aerodinamica sulla telecamera durante lo stallo

@export_group("Superfici e Comandi")
@export var aileron_max_deg: float = 6.0    # Escursione massima alettoni (Stick Sx X / A-D) in gradi
@export var elevator_max_deg: float = 10.0  # Escursione massima equilibratore (Stick Sx Y / W-S) in gradi
@export var rudder_max_deg: float = 16.0    # Escursione massima timone di coda (L2-R2 / Q-E) in gradi
@export var tail_efficiency: float = 0.85   # Efficacia stabilizzatrice dell'equilibratore di coda
@export var fin_efficiency: float = 0.30    # Efficacia della deriva verticale / timone
@export var control_smoothness: float = 8.0 # Velocità con cui il pilota muove cloche, alettoni e timone
@export var high_speed_control_scale: float = 0.0 # Riduzione autorità comandi sopra cruise_speed (0.0 = disattivo, ~0.65 per jet)

@export_group("Controller / Gamepad")
@export var joy_deadzone: float = 0.12          # Zona morta levette analogiche per evitare drift
@export var joy_sensitivity_curve: float = 1.5  # Curva di risposta analogica (1.0 = lineare, >1.0 = più preciso al centro)
@export var invert_joy_pitch: bool = false      # Inverti asse verticale dello stick sinistro

@export_group("Motore e Spinta Reale")
@export var thrust_model: ThrustModels.Type = ThrustModels.Type.PROPELLER # Modello di spinta (vedi thrust_models.gd)
@export var cruise_speed: float = 26.0      # Velocità di equilibrio a manetta di crociera (m/s)
@export var cruise_thrust: float = 0.95     # Spinta necessaria per vincere la resistenza a crociera (m/s², L/D ≈ 10.3)
@export var max_thrust: float = 5.0         # Spinta statica massima (o spinta militare a secco per jet) (m/s²)
@export var prop_max_speed_ratio: float = 2.0 # Solo PROPELLER: rapporto velocità di spinta nulla / cruise_speed
@export var afterburner_threshold: float = 0.80 # Solo TURBOFAN_AFTERBURNER: soglia manetta ingresso postbruciatore
@export var afterburner_multiplier: float = 1.55 # Solo TURBOFAN_AFTERBURNER: moltiplicatore spinta al 100% di manetta
@export var afterburner_fuel_mult: float = 2.6   # Solo TURBOFAN_AFTERBURNER: moltiplicatore consumo in postbruciatore
@export var throttle_rate: float = 0.45     # Velocità con cui R1/L1 (o Shift/Ctrl) spostano la manetta (0..100%)
@export var gravity: float = 9.81           # Accelerazione di gravità terrestre (m/s²)
@export var inertia_pitch: float = 8.0      # Momento d'inerzia beccheggio (asse X)
@export var inertia_yaw: float = 14.0       # Momento d'inerzia imbardata (asse Y)
@export var inertia_roll: float = 6.0       # Momento d'inerzia rollio (asse Z)

@export_group("Carburante e Autonomia")
@export var empty_mass_kg: float = 420.0         # Massa a vuoto + pilota (kg)
@export var fuel_density_kg_per_l: float = 0.72  # Densità carburante Avgas 100LL (kg/litro)
@export var max_fuel: float = 100.0              # Capienza massima del serbatoio (litri)
@export var fuel_consumption_idle: float = 0.015 # Consumo a manetta minima (litri/sec)
@export var fuel_consumption_max: float = 0.1    # Consumo a manetta 100% (litri/sec)
@export var refuel_rate: float = 10.0            # Velocità di rifornimento alla pompa (litri/sec)

@export_group("Telecamera Dinamica")
@export var base_fov: float = 72.0
@export var boost_fov: float = 88.0
@export var horizon_stabilization: float = 0.5
@export var pitch_stabilization: float = 0.25
@export var yaw_stabilization: float = 0.18
@export var camera_max_look_deg: float = 90.0

@export_group("Visuale Cockpit (Prima Persona)")
@export var cockpit_camera_offset: Vector3 = Vector3(0.0, 0.66, 1.10) # Fallback se manca CockpitCameraMount
@export var cockpit_fov: float = 74.0
@export var cockpit_max_yaw_deg: float = 115.0
@export var cockpit_max_pitch_up_deg: float = 65.0
@export var cockpit_max_pitch_down_deg: float = 40.0
