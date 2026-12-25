class_name PropellerAudio
extends Node

# Sintetizzatore procedurale motore 4 cilindri boxer + elica bipala (stile Piper J-3 Cub).
# Architettura a costo ~0 ms/frame:
# - Base continua: 4 AudioStreamWAV ciclici pre-bakati (Minimo, Crociera, Pieno Carico + Elica).
# - Scoppiettio organico: 4 varianti one-shot di scoppi di scarico pre-bakate, sparate con
#   frequenza, intensità e jitter casuali legati alla manetta sullo stesso bus filtrato.

const SAMPLE_RATE: int = 22050
const BUS_NAME: String = "PropEngine"

const IDLE_REF_HZ: float = 24.0    # ~720 RPM
const CRUISE_REF_HZ: float = 46.0  # ~1380 RPM
const POWER_REF_HZ: float = 72.0   # ~2160 RPM
const PROP_REF_HZ: float = 48.0

const CYL_PATTERN: Array[float] = [1.0, 0.76, 1.14, 0.84]
const POP_POOL_SIZE: int = 4

static var _wav_cache: Dictionary = {}

var _idle_player: AudioStreamPlayer
var _cruise_player: AudioStreamPlayer
var _power_player: AudioStreamPlayer
var _prop_player: AudioStreamPlayer
var _pop_players: Array[AudioStreamPlayer] = []
var _pop_player_idx: int = 0
var _lowpass: AudioEffectLowPassFilter

var _target_throttle: float = 0.0
var _smooth_throttle: float = 0.0
var _target_prop_ratio: float = 0.0
var _smooth_prop_ratio: float = 0.0
var _target_airspeed: float = 0.0
var _wander_time: float = 0.0
var _pop_timer: float = 0.08

func _ready() -> void:
	_setup_audio_bus()
	_ensure_baked_wavs()

	_idle_player = _create_loop_player(_wav_cache["idle"], BUS_NAME)
	_cruise_player = _create_loop_player(_wav_cache["cruise"], BUS_NAME)
	_power_player = _create_loop_player(_wav_cache["power"], BUS_NAME)
	_prop_player = _create_loop_player(_wav_cache["prop"], BUS_NAME)

	for i in range(POP_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = BUS_NAME
		add_child(p)
		_pop_players.append(p)

func set_engine_state(throttle: float, forward_speed: float) -> void:
	_target_throttle = clamp(throttle, 0.0, 1.0)
	var windmill: float = clamp(forward_speed / 45.0, 0.0, 0.30)
	_target_prop_ratio = clamp(max(_target_throttle, windmill * 0.80) + _target_throttle * 0.12 * windmill, 0.0, 1.1)
	_target_airspeed = max(0.0, forward_speed)

func _process(delta: float) -> void:
	var spool_rate: float = 2.8 if _target_throttle > _smooth_throttle else 1.9
	_smooth_throttle = move_toward(_smooth_throttle, _target_throttle, spool_rate * delta)
	_smooth_prop_ratio = move_toward(_smooth_prop_ratio, _target_prop_ratio, 2.2 * delta)
	_wander_time += delta

	var rpm_ratio: float = clamp(_smooth_throttle * 0.90 + _smooth_prop_ratio * 0.10, 0.0, 1.0)
	var wander_amp: float = lerp(0.016, 0.004, rpm_ratio)
	var organic_drift: float = 1.0 + wander_amp * (0.65 * sin(_wander_time * 2.1) + 0.35 * sin(_wander_time * 5.3))

	var firing_hz: float = lerp(21.0, 78.0, rpm_ratio) * organic_drift
	var prop_hz: float = lerp(19.0, 74.0, clamp(_smooth_prop_ratio, 0.0, 1.1)) * organic_drift

	# Crossfade equal-power tra i 3 regimi motore (Idle -> Cruise -> Power)
	var t_low: float = clamp((rpm_ratio - 0.06) / 0.44, 0.0, 1.0)
	var t_high: float = clamp((rpm_ratio - 0.46) / 0.44, 0.0, 1.0)

	var w_idle: float = cos(t_low * PI * 0.5)
	var w_cruise: float = sin(t_low * PI * 0.5) * cos(t_high * PI * 0.5)
	var w_power: float = sin(t_high * PI * 0.5)

	var eng_gain: float = lerp(0.62, 1.0, rpm_ratio)
	# Elica tenuta più discreta per non dare effetto "ventola rumorosa"
	var prop_gain: float = lerp(0.04, 0.20, clamp(_smooth_prop_ratio, 0.0, 1.0)) + clamp(_target_airspeed / 120.0, 0.0, 0.06)

	_apply_layer(_idle_player, firing_hz / IDLE_REF_HZ, w_idle * eng_gain, -5.0)
	_apply_layer(_cruise_player, firing_hz / CRUISE_REF_HZ, w_cruise * eng_gain, -4.5)
	_apply_layer(_power_player, firing_hz / POWER_REF_HZ, w_power * eng_gain, -4.0)
	_apply_layer(_prop_player, prop_hz / PROP_REF_HZ, prop_gain, -12.0)

	# Scoppiettii rari e discreti in sottofondo (non devono mai coprire la base motore)
	_update_exhaust_pops(delta, rpm_ratio)

	# Filtro passa-basso dinamico legato al carico (apre lo scarico dando gas, ovatta in rilascio)
	if _lowpass:
		var load_factor: float = clamp(_smooth_throttle * 0.85 + max(0.0, _target_throttle - _smooth_throttle) * 0.45, 0.0, 1.0)
		_lowpass.cutoff_hz = lerp(820.0, 4200.0, load_factor)

func _update_exhaust_pops(delta: float, rpm_ratio: float) -> void:
	_pop_timer -= delta
	if _pop_timer > 0.0:
		return

	var pops: Array = _wav_cache["pops"]
	var wav: AudioStreamWAV = pops[randi() % pops.size()]

	# Accelerando o in rilascio (overrun) lo scoppiettio è leggermente più presente, ma sempre discreto
	var throttle_change: float = abs(_target_throttle - _smooth_throttle)
	var pop_intensity: float = clamp(lerp(0.35, 0.85, rpm_ratio) + throttle_change * 0.30, 0.30, 1.0)
	var pop_db: float = lerp(-17.5, -10.5, pop_intensity) + randf_range(-2.0, 1.5)
	var pop_pitch: float = lerp(0.75, 1.15, rpm_ratio) * randf_range(0.88, 1.12)

	var p: AudioStreamPlayer = _pop_players[_pop_player_idx]
	_pop_player_idx = (_pop_player_idx + 1) % _pop_players.size()
	p.stop()
	p.stream = wav
	p.volume_db = pop_db
	p.pitch_scale = clamp(pop_pitch, 0.6, 1.5)
	p.play()

	# Frequenza molto più rada (~1.2–3.2 scoppi/sec, più rari al minimo e un po' più frequenti salendo di giri)
	var base_rate_hz: float = lerp(1.3, 3.2, rpm_ratio)
	var jitter_mult: float = randf_range(0.55, 1.75)
	_pop_timer = (1.0 / base_rate_hz) * jitter_mult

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
		lpf.cutoff_hz = 950.0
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
	_wav_cache["idle"] = _bake_boxer_layer(IDLE_REF_HZ, 72, 10.5, 4.1, 0.15, 0.24, 10101)
	_wav_cache["cruise"] = _bake_boxer_layer(CRUISE_REF_HZ, 128, 6.2, 3.1, 0.08, 0.18, 20202)
	_wav_cache["power"] = _bake_boxer_layer(POWER_REF_HZ, 180, 4.3, 2.6, 0.06, 0.28, 30303)
	_wav_cache["prop"] = _bake_propeller_layer(PROP_REF_HZ, 156, 40404)
	_wav_cache["pops"] = [
		_bake_exhaust_pop(0.052, 115.0, 0.55, 61001),
		_bake_exhaust_pop(0.044, 145.0, 0.70, 62002),
		_bake_exhaust_pop(0.062, 95.0, 0.45, 63003),
		_bake_exhaust_pop(0.038, 175.0, 0.80, 64004)
	]

# Singolo scoppio di scarico cupo e morbido (evita l'effetto "popcorn" secco)
func _bake_exhaust_pop(duration: float, pipe_hz: float, snap_amt: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var ph: float = 0.0
	var lp_body: float = 0.0
	var lp_out: float = 0.0

	for i in range(n):
		var t: float = float(i) * inv_rate
		var env_thump: float = min(1.0, t / 0.004) * exp(-t * 46.0)
		var f: float = pipe_hz * (0.55 + 0.45 * exp(-t * 60.0))
		ph += f * inv_rate

		var white: float = rng.randf_range(-1.0, 1.0)
		lp_body = lerp(lp_body, white, 0.10)

		var raw: float = env_thump * (0.75 * sin(ph * TAU) + (0.45 + 0.30 * snap_amt) * lp_body)
		lp_out = lerp(lp_out, raw, 0.25)
		buf[i] = clamp(tanh(lp_out * 1.5), -0.94, 0.94)

	return _pack_wav(buf, SAMPLE_RATE, false)

func _bake_boxer_layer(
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
	var phase_inc: float = ref_hz / float(SAMPLE_RATE)
	var cyl_index: int = 0
	var cyl_strength: float = CYL_PATTERN[0]
	var cyl_tone: float = 1.0
	var comb_lp: float = 0.0
	var out_lp: float = 0.0

	for i in range(n):
		phase += phase_inc
		if phase >= 1.0:
			phase -= 1.0
			cyl_index = (cyl_index + 1) % 4
			cyl_strength = CYL_PATTERN[cyl_index] * rng.randf_range(1.0 - jitter_amt, 1.0 + jitter_amt)
			cyl_tone = rng.randf_range(0.92, 1.08)

		var attack: float = min(1.0, phase * 26.0)
		var env: float = attack * exp(-phase * decay_rate)

		var crank_thump: float = sin(phase * TAU)
		var warm_harm: float = sin(phase * TAU * 2.0 + 0.35) * 0.40
		var exhaust_bark: float = sin(phase * TAU * res_cycles * cyl_tone) * 0.58
		comb_lp = lerp(comb_lp, rng.randf_range(-1.0, 1.0), 0.16)
		var comb_grit: float = comb_lp * env * grit

		var raw: float = env * (0.58 * crank_thump + warm_harm + exhaust_bark) * cyl_strength + comb_grit
		out_lp = lerp(out_lp, raw, 0.52)
		buf[i] = clamp(tanh(out_lp * 1.35), -0.94, 0.94)

	var xfade: int = int(round(2.0 * float(SAMPLE_RATE) / ref_hz))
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

		var blade_tone: float = (
			0.65 * sin(phase * TAU) +
			0.28 * sin(phase * TAU * 2.0 + 0.2) +
			0.10 * sin(phase * TAU * 3.0)
		)
		var white: float = rng.randf_range(-1.0, 1.0)
		air_lp = lerp(air_lp, white, 0.07)
		air_lp2 = lerp(air_lp2, air_lp, 0.10)
		var blade_mod: float = 0.60 + 0.40 * sin(phase * TAU)
		var blade_whoosh: float = air_lp2 * blade_mod * 0.45

		var sample: float = blade_tone * 0.55 + blade_whoosh
		buf[i] = clamp(tanh(sample * 1.05), -0.92, 0.92)

	var xfade: int = int(round(4.0 * float(SAMPLE_RATE) / ref_hz))
	_apply_seamless_loop(buf, xfade)
	return _pack_wav(buf, SAMPLE_RATE, true)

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
		var tail_fade: int = mini(int(float(mix_rate) * 0.004), n / 4)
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
