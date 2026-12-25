extends AudioStreamPlayer

var sample_rate: float = 16000.0#44100.0
var prop_phase: float = 0.0
var firing_phase: float = 0.0
var wander_time: float = 0.0
var air_lp: float = 0.0

var target_throttle: float = 0.0
var smooth_throttle: float = 0.0
var target_prop_ratio: float = 0.0
var smooth_prop_ratio: float = 0.0
var target_airspeed: float = 0.0

var cyl_index: int = 0
var cyl_strength: float = 1.0
var cyl_tone: float = 1.0
var prev_firing_phase: float = 0.0

# Accento asimmetrico dei 4 cilindri Boxer (crea il tipico ritmo "pa-PA-pu-pa")
const CYL_PATTERN: Array[float] = [1.0, 0.78, 1.12, 0.85]

func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = sample_rate
	gen.buffer_length = 0.06
	stream = gen
	volume_db = -5.0
	play()

func set_engine_state(throttle: float, forward_speed: float) -> void:
	target_throttle = clamp(throttle, 0.0, 1.0)
	var windmill: float = clamp(forward_speed / 45.0, 0.0, 0.25)
	target_prop_ratio = clamp(max(target_throttle, windmill * 0.75) + target_throttle * 0.12 * windmill, 0.0, 1.1)
	target_airspeed = forward_speed

func _process(delta: float) -> void:
	smooth_throttle = move_toward(smooth_throttle, target_throttle, 2.6 * delta)
	smooth_prop_ratio = move_toward(smooth_prop_ratio, target_prop_ratio, 2.2 * delta)
	wander_time += delta

	var playback := get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return

	var frames: int = playback.get_frames_available()
	if frames <= 0:
		return

	# Leggera oscillazione naturale del regime
	var organic_drift: float = 1.0 + 0.025 * sin(wander_time * 1.9) + 0.015 * sin(wander_time * 4.7)

	# Elica bipala: da ~20 Hz (600 RPM) a ~78 Hz (2350 RPM)
	var rpm_ratio: float = clamp(smooth_throttle * 0.92 + smooth_prop_ratio * 0.08, 0.0, 1.0)
	var firing_freq: float = lerp(21.0, 78.0, rpm_ratio) * organic_drift
	var firing_inc: float = firing_freq / sample_rate

	var prop_freq: float = lerp(18.0, 74.0, smooth_prop_ratio) * organic_drift
	var prop_inc: float = prop_freq / sample_rate

	# Forma dello scoppio: più secca e staccata al minimo, più piena a tutto gas
	var decay_rate: float = lerp(9.5, 4.8, rpm_ratio)
	var exhaust_res_cycles: float = lerp(4.2, 2.6, rpm_ratio)
	var eng_amp: float = lerp(0.32, 0.48, rpm_ratio)
	var prop_amp: float = lerp(0.05, 0.16, clamp(smooth_prop_ratio, 0.0, 1.0))
	var air_amp: float = clamp(target_airspeed / 65.0, 0.0, 0.04)

	for i in range(frames):
		prev_firing_phase = firing_phase
		firing_phase = fmod(firing_phase + firing_inc, 1.0)
		prop_phase = fmod(prop_phase + prop_inc, 1.0)

		# Ad ogni singolo scoppio di un cilindro, calcola il carattere di quel colpo
		if firing_phase < prev_firing_phase:
			cyl_index = (cyl_index + 1) % 4
			var jitter: float = randf_range(0.86, 1.14) if smooth_throttle < 0.35 else randf_range(0.93, 1.07)
			cyl_strength = CYL_PATTERN[cyl_index] * jitter
			cyl_tone = randf_range(0.92, 1.08)

		# Inviluppo netto dello scoppio del cilindro (attacco istantaneo, decadimento rapido)
		var attack: float = min(1.0, firing_phase * 28.0)
		var env: float = attack * exp(-firing_phase * decay_rate)

		# Corpo dello scoppio: risonanza dello scarico + botta grave del pistone
		var exhaust_bark: float = sin(firing_phase * TAU * exhaust_res_cycles * cyl_tone)
		var crank_thump: float = sin(firing_phase * TAU)
		var cylinder_pop: float = env * (0.62 * exhaust_bark + 0.55 * crank_thump) * cyl_strength

		# Leggero soffio delle pale dell'elica (senza rumore bianco da aspirapolvere)
		var prop_wave: float = 0.7 * sin(prop_phase * TAU) + 0.3 * sin(prop_phase * TAU * 2.0)

		# Minimo fruscio d'aria legato solo alla velocità di volo
		air_lp = lerp(air_lp, randf_range(-1.0, 1.0), 0.08)

		var raw_mix: float = (cylinder_pop * eng_amp) + (prop_wave * prop_amp) + (air_lp * air_amp)
		var sample: float = clamp(tanh(raw_mix * 1.25), -0.90, 0.90)
		playback.push_frame(Vector2(sample, sample))
