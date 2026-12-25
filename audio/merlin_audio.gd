class_name MerlinAudio
extends Node

# Sintetizzatore procedurale motore V12 Rolls-Royce Merlin + elica tripala (Spitfire Mk.IX).
# Architettura a costo ~0 ms/frame:
# - 3 layer V12 pre-bakati a 22050 Hz (Idle, Cruise, Power) con alternanza delle 2 bancate
#   (sub-armonica grave + ringhio baritonale pieno dei 12 cilindri) + layer elica tripala.
# - Filtro passa-basso C++ su bus "MerlinEngine" che apre lo scarico sotto carico.
# - Rari borbottii di scarico in rilascio (overrun) quando togli manetta.

const SAMPLE_RATE: int = 22050
const BUS_NAME: String = "MerlinEngine"

# Frequenze di scoppio V12 (6 scoppi per giro albero: ~56 Hz al minimo -> ~192 Hz a tutto gas)
const IDLE_REF_HZ: float = 60.0
const CRUISE_REF_HZ: float = 116.0
const POWER_REF_HZ: float = 178.0
const PROP_REF_HZ: float = 66.0

const BANK_PATTERN: Array[float] = [1.0, 0.90, 1.06, 0.88, 1.04, 0.92]

static var _wav_cache: Dictionary = {}

var _idle_player: AudioStreamPlayer
var _cruise_player: AudioStreamPlayer
var _power_player: AudioStreamPlayer
var _prop_player: AudioStreamPlayer
var _burble_player: AudioStreamPlayer
var _lowpass: AudioEffectLowPassFilter

var _target_throttle: float = 0.0
var _smooth_throttle: float = 0.0
var _target_prop_ratio: float = 0.0
var _smooth_prop_ratio: float = 0.0
var _target_airspeed: float = 0.0
var _wander_time: float = 0.0
var _burble_timer: float = 0.4

func _ready() -> void:
	_setup_audio_bus()
	_ensure_baked_wavs()

	_idle_player = _create_loop_player(_wav_cache["idle"], BUS_NAME)
	_cruise_player = _create_loop_player(_wav_cache["cruise"], BUS_NAME)
	_power_player = _create_loop_player(_wav_cache["power"], BUS_NAME)
	_prop_player = _create_loop_player(_wav_cache["prop"], BUS_NAME)

	_burble_player = AudioStreamPlayer.new()
	_burble_player.bus = BUS_NAME
	add_child(_burble_player)

func set_engine_state(throttle: float, forward_speed: float) -> void:
	_target_throttle = clamp(throttle, 0.0, 1.0)
	var windmill: float = clamp(forward_speed / 75.0, 0.0, 0.35)
	_target_prop_ratio = clamp(max(_target_throttle, windmill * 0.80) + _target_throttle * 0.12 * windmill, 0.0, 1.1)
	_target_airspeed = max(0.0, forward_speed)

func _process(delta: float) -> void:
	var spool_rate: float = 2.4 if _target_throttle > _smooth_throttle else 1.5
	_smooth_throttle = move_toward(_smooth_throttle, _target_throttle, spool_rate * delta)
	_smooth_prop_ratio = move_toward(_smooth_prop_ratio, _target_prop_ratio, 2.0 * delta)
	_wander_time += delta

	var rpm_ratio: float = clamp(_smooth_throttle * 0.88 + _smooth_prop_ratio * 0.12, 0.0, 1.0)
	var wander_amp: float = lerp(0.010, 0.003, rpm_ratio)
	var organic_drift: float = 1.0 + wander_amp * (0.65 * sin(_wander_time * 1.8) + 0.35 * sin(_wander_time * 4.4))

	var firing_hz: float = lerp(54.0, 192.0, rpm_ratio) * organic_drift
	var prop_hz: float = lerp(26.0, 96.0, clamp(_smooth_prop_ratio, 0.0, 1.1)) * organic_drift

	# Crossfade equal-power tra Idle -> Cruise -> Power
	var t_low: float = clamp((rpm_ratio - 0.05) / 0.45, 0.0, 1.0)
	var t_high: float = clamp((rpm_ratio - 0.45) / 0.45, 0.0, 1.0)

	var w_idle: float = cos(t_low * PI * 0.5)
	var w_cruise: float = sin(t_low * PI * 0.5) * cos(t_high * PI * 0.5)
	var w_power: float = sin(t_high * PI * 0.5)

	var eng_gain: float = lerp(0.62, 1.0, rpm_ratio)
	var prop_gain: float = lerp(0.04, 0.22, clamp(_smooth_prop_ratio, 0.0, 1.0)) + clamp(_target_airspeed / 140.0, 0.0, 0.08)

	_apply_layer(_idle_player, firing_hz / IDLE_REF_HZ, w_idle * eng_gain, -5.0)
	_apply_layer(_cruise_player, firing_hz / CRUISE_REF_HZ, w_cruise * eng_gain, -4.5)
	_apply_layer(_power_player, firing_hz / POWER_REF_HZ, w_power * eng_gain, -3.5)
	_apply_layer(_prop_player, prop_hz / PROP_REF_HZ, prop_gain, -12.0)

	# Raro borbottio di scarico in rilascio (quando chiudi manetta ad alti giri)
	var decel_overrun: float = clamp((_smooth_throttle - _target_throttle) * 2.5, 0.0, 1.0)
	_burble_timer -= delta
	if _burble_timer <= 0.0 and decel_overrun > 0.18:
		_burble_player.stop()
		_burble_player.stream = _wav_cache["burble"]
		_burble_player.volume_db = lerp(-16.0, -9.5, decel_overrun)
		_burble_player.pitch_scale = lerp(0.82, 1.18, rpm_ratio) * randf_range(0.90, 1.10)
		_burble_player.play()
		_burble_timer = randf_range(0.22, 0.48)

	if _lowpass:
		var load_factor: float = clamp(_smooth_throttle * 0.85 + max(0.0, _target_throttle - _smooth_throttle) * 0.50, 0.0, 1.0)
		_lowpass.cutoff_hz = lerp(740.0, 4600.0, load_factor)

func _apply_layer(player: AudioStreamPlayer, pitch: float, linear_gain: float, base_db: float) -> void:
	player.pitch_scale = clamp(pitch, 0.45, 2.2)
	if linear_gain <= 0.001:
		player.volume_db = -80.0
	else:
		player.volume_db = base_db + linear_to_db(linear_gain)

func _setup_audio_bus() -> void:
	var bus_idx: int = AudioServer.get_bus_index(BUS_NAME)
	if bus_idx == -1:
		bus_idx = AudioServer.bus_count
		AudioServer.add_bus(bus_idx)
		AudioServer.set_bus_name(bus_idx, BUS_NAME)
		AudioServer.set_bus_send(bus_idx, "Master")

		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 850.0
		lpf.resonance = 0.55
		AudioServer.add_bus_effect(bus_idx, lpf)
		_lowpass = lpf
		return

	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var fx := AudioServer.get_bus_effect(bus_idx, i)
		if fx is AudioEffectLowPassFilter:
			_lowpass = fx
			return

func _create_loop_player(wav: AudioStreamWAV, bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.bus = bus_name
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p

func _ensure_baked_wavs() -> void:
	if not _wav_cache.is_empty():
		return
	_wav_cache["idle"] = _bake_v12_layer(IDLE_REF_HZ, 168, 6.8, 2.8, 0.09, 0.22, 50101)
	_wav_cache["cruise"] = _bake_v12_layer(CRUISE_REF_HZ, 312, 4.4, 2.3, 0.05, 0.20, 50202)
	_wav_cache["power"] = _bake_v12_layer(POWER_REF_HZ, 444, 3.1, 2.0, 0.04, 0.30, 50303)
	_wav_cache["prop"] = _bake_propeller_layer(PROP_REF_HZ, 198, 50404)
	_wav_cache["burble"] = _bake_overrun_burble(0.085, 50505)

# Sintesi V12 Merlin: scoppi ravvicinati + sub-armonica delle 2 bancate (rombo vellutato e baritonale)
func _bake_v12_layer(
	ref_hz: float,
	num_firings: int,
	decay_rate: float,
	res_cycles: float,
	jitter_amt: float,
	grit: float,
	seed_val: int
) -> AudioStreamWAV:
	var duration: float = float(num_firings) / ref_hz
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var phase: float = 0.0
	var bank_phase: float = 0.0
	var phase_inc: float = ref_hz / float(SAMPLE_RATE)
	var bank_inc: float = (ref_hz * 0.5) / float(SAMPLE_RATE)
	var cyl_idx: int = 0
	var cyl_str: float = 1.0
	var cyl_tone: float = 1.0
	var comb_lp: float = 0.0
	var out_lp: float = 0.0

	for i in range(n):
		phase += phase_inc
		bank_phase = fmod(bank_phase + bank_inc, 1.0)
		if phase >= 1.0:
			phase -= 1.0
			cyl_idx = (cyl_idx + 1) % BANK_PATTERN.size()
			cyl_str = BANK_PATTERN[cyl_idx] * rng.randf_range(1.0 - jitter_amt, 1.0 + jitter_amt)
			cyl_tone = rng.randf_range(0.95, 1.05)

		var attack: float = min(1.0, phase * 22.0)
		var env: float = attack * exp(-phase * decay_rate)

		# Corpo V12: fondamentale scoppio + risonanza scarico multi-tubo + sub-armonica di bancata
		var pulse: float = sin(phase * TAU)
		var exhaust_snarl: float = sin(phase * TAU * res_cycles * cyl_tone) * 0.52
		var bank_growl: float = sin(bank_phase * TAU) * 0.42 + sin(bank_phase * TAU * 3.0) * 0.18
		comb_lp = lerp(comb_lp, rng.randf_range(-1.0, 1.0), 0.18)

		var raw: float = env * (0.55 * pulse + exhaust_snarl) * cyl_str + bank_growl * 0.36 + comb_lp * env * grit
		out_lp = lerp(out_lp, raw, 0.48)
		buf[i] = clamp(tanh(out_lp * 1.45), -0.94, 0.94)

	var xfade: int = int(round(6.0 * float(SAMPLE_RATE) / ref_hz))
	_apply_seamless_loop(buf, xfade)
	return _pack_wav(buf, SAMPLE_RATE, true)

func _bake_propeller_layer(ref_hz: float, num_passes: int, seed_val: int) -> AudioStreamWAV:
	var duration: float = float(num_passes) / ref_hz
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var phase: float = 0.0
	var phase_inc: float = ref_hz / float(SAMPLE_RATE)
	var air_lp: float = 0.0
	var air_lp2: float = 0.0

	for i in range(n):
		phase += phase_inc
		if phase >= 1.0:
			phase -= 1.0

		var blade_tone: float = 0.62 * sin(phase * TAU) + 0.30 * sin(phase * TAU * 2.0) + 0.12 * sin(phase * TAU * 3.0)
		air_lp = lerp(air_lp, rng.randf_range(-1.0, 1.0), 0.08)
		air_lp2 = lerp(air_lp2, air_lp, 0.12)
		var sample: float = blade_tone * 0.52 + air_lp2 * (0.60 + 0.40 * sin(phase * TAU)) * 0.40
		buf[i] = clamp(tanh(sample * 1.1), -0.92, 0.92)

	var xfade: int = int(round(6.0 * float(SAMPLE_RATE) / ref_hz))
	_apply_seamless_loop(buf, xfade)
	return _pack_wav(buf, SAMPLE_RATE, true)

func _bake_overrun_burble(duration: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var ph: float = 0.0
	var lp: float = 0.0

	for i in range(n):
		var t: float = float(i) * inv_rate
		var env: float = min(1.0, t / 0.005) * exp(-t * 36.0)
		ph += lerp(105.0, 68.0, t / duration) * inv_rate
		lp = lerp(lp, rng.randf_range(-1.0, 1.0), 0.12)
		buf[i] = clamp(tanh(env * (0.75 * sin(ph * TAU) + 0.55 * lp) * 1.5), -0.94, 0.94)

	return _pack_wav(buf, SAMPLE_RATE, false)

func _apply_seamless_loop(buf: PackedFloat32Array, xfade: int) -> void:
	var n: int = buf.size()
	var fade: int = mini(xfade, n / 4)
	for i in range(fade):
		var t: float = float(i) / float(fade)
		var tail_idx: int = n - fade + i
		buf[i] = buf[tail_idx] * cos(t * PI * 0.5) + buf[i] * sin(t * PI * 0.5)

func _pack_wav(samples: PackedFloat32Array, mix_rate: int, loop: bool) -> AudioStreamWAV:
	var n: int = samples.size()
	if not loop:
		var tail_fade: int = mini(int(float(mix_rate) * 0.005), n / 4)
		for i in range(tail_fade):
			var idx: int = n - tail_fade + i
			samples[idx] *= 1.0 - (float(i) / float(tail_fade))

	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var s: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = s & 0xFF
		bytes[i * 2 + 1] = (s >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = bytes
	return wav
