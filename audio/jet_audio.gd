class_name JetAudio
extends Node

# Sintetizzatore procedurale bimotore turbofan + postbruciatore (stile F-15 F100).
# Ottimizzato per ~0 ms/frame in gioco: pre-genera 3 loop AudioStreamWAV a 22050 Hz
# una sola volta in _ready() e in _process() modula solo pitch_scale e volume_db.

var _turbine_player: AudioStreamPlayer
var _roar_player: AudioStreamPlayer
var _ab_player: AudioStreamPlayer

var _target_throttle: float = 0.0
var _smooth_throttle: float = 0.0
var _target_ab: float = 0.0
var _smooth_ab: float = 0.0
var _target_speed: float = 0.0

func _ready() -> void:
	_turbine_player = _create_loop_player(_bake_turbine_whine_wav(22050, 0.5), -26.0)
	_roar_player = _create_loop_player(_bake_jet_roar_wav(22050, 2.4), -22.0)
	_ab_player = _create_loop_player(_bake_afterburner_wav(22050, 2.2), -60.0)

func set_engine_state(throttle: float, forward_speed: float) -> void:
	_target_throttle = clamp(throttle, 0.0, 1.0)
	_target_speed = max(0.0, forward_speed)

func set_afterburner(ratio: float) -> void:
	_target_ab = clamp(ratio, 0.0, 1.0)

func _process(delta: float) -> void:
	var spool_rate: float = 1.8 if _target_throttle > _smooth_throttle else 1.2
	_smooth_throttle = move_toward(_smooth_throttle, _target_throttle, spool_rate * delta)
	_smooth_ab = move_toward(_smooth_ab, _target_ab, 3.5 * delta)

	var speed_norm: float = clamp(_target_speed / 150.0, 0.0, 1.0)

	# 1. Fischio metallico ad alta frequenza del compressore (più evidente al minimo e in spool-up)
	_turbine_player.pitch_scale = lerp(0.68, 1.48, _smooth_throttle) + speed_norm * 0.06
	var whine_db: float = lerp(-23.0, -18.0, _smooth_throttle) - _smooth_ab * 4.0
	_turbine_player.volume_db = whine_db

	# 2. Scarico jet broadband (bassi profondi + soffio turbolento ad alta frequenza)
	var roar_drive: float = clamp(_smooth_throttle * 0.88 + speed_norm * 0.22, 0.0, 1.0)
	_roar_player.pitch_scale = lerp(0.64, 1.32, roar_drive)
	_roar_player.volume_db = lerp(-21.0, -4.5, roar_drive)

	# 3. Tuono e crepitio aperiodico del postbruciatore
	if _smooth_ab > 0.01:
		_ab_player.pitch_scale = lerp(0.90, 1.16, _smooth_ab)
		_ab_player.volume_db = lerp(-24.0, -2.5, _smooth_ab)
	else:
		_ab_player.volume_db = -60.0

func _create_loop_player(wav: AudioStreamWAV, initial_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.volume_db = initial_db
	add_child(p)
	p.play()
	return p

func _pack_wav(samples: PackedFloat32Array, mix_rate: int) -> AudioStreamWAV:
	var n: int = samples.size()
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
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = bytes
	return wav

# Crossfade equal-power sul punto di giunzione per loop 100% privo di click
func _apply_seamless_loop(buf: PackedFloat32Array, xfade: int) -> void:
	var n: int = buf.size()
	var fade: int = mini(xfade, n / 4)
	for i in range(fade):
		var t: float = float(i) / float(fade)
		var tail_idx: int = n - fade + i
		buf[i] = buf[tail_idx] * cos(t * PI * 0.5) + buf[i] * sin(t * PI * 0.5)

# Layer 1: Fischio compressore turbofan (1.6–3.3 kHz, pulito, senza battimenti lenti da ventilatore)
func _bake_turbine_whine_wav(rate: int, duration: float) -> AudioStreamWAV:
	var n: int = int(rate * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var inv_rate: float = 1.0 / float(rate)
	for i in range(n):
		var t: float = float(i) * inv_rate
		# Frequenze multiple di 2 Hz per loop esatto su 0.5s
		var s: float = (
			sin(TAU * 1680.0 * t) * 0.42 +
			sin(TAU * 2520.0 * t) * 0.28 +
			sin(TAU * 3360.0 * t) * 0.16 +
			sin(TAU * 840.0 * t) * 0.10
		)
		buf[i] = clamp(s * 0.75, -0.95, 0.95)
	return _pack_wav(buf, rate)

# Layer 2: Scarico jet broadband (rumore rosa 3 bande + risonanza tubo di scarico + aria viva)
func _bake_jet_roar_wav(rate: int, duration: float) -> AudioStreamWAV:
	var n: int = int(rate * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var b0: float = 0.0
	var b1: float = 0.0
	var b2: float = 0.0
	var sub_lp: float = 0.0
	var air_hp_prev: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 15001
	for i in range(n):
		var white: float = rng.randf_range(-1.0, 1.0)
		# Filtro rumore rosa (spettro 1/f naturale del getto d'aria ad alta velocità)
		b0 = 0.997 * b0 + white * 0.029
		b1 = 0.985 * b1 + white * 0.032
		b2 = 0.950 * b2 + white * 0.048
		var pink: float = (b0 + b1 + b2 + white * 0.14)

		# Corpo grave profondo dello scarico (60-160 Hz)
		sub_lp = lerp(sub_lp, white, 0.025)
		# Componente alta croccante (taglio dell'aria ad alta velocità)
		var air_shear: float = (white - air_hp_prev) * 0.18
		air_hp_prev = white

		var sample: float = pink * 0.95 + sub_lp * 2.4 + air_shear
		buf[i] = clamp(tanh(sample * 0.85), -0.94, 0.94)
	_apply_seamless_loop(buf, int(rate * 0.18))
	return _pack_wav(buf, rate)

# Layer 3: Tuono del postbruciatore (sub-bass massiccio + crepitio stocastico aperiodico)
func _bake_afterburner_wav(rate: int, duration: float) -> AudioStreamWAV:
	var n: int = int(rate * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var sub_lp: float = 0.0
	var mid_lp: float = 0.0
	var crackle_env: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 22015
	for i in range(n):
		var white: float = rng.randf_range(-1.0, 1.0)
		sub_lp = lerp(sub_lp, white, 0.022)
		mid_lp = lerp(mid_lp, white, 0.18)

		# Crepitio aperiodico casuale (shock-cell noise reale del postbruciatore, zero LFO ciclico)
		if rng.randf() < 0.008:
			crackle_env = max(crackle_env, rng.randf_range(0.55, 1.0))
		crackle_env *= 0.988

		var crackle: float = white * crackle_env * 0.55
		var sample: float = sub_lp * 3.8 + mid_lp * 0.95 + crackle
		buf[i] = clamp(tanh(sample * 1.15), -0.95, 0.95)
	_apply_seamless_loop(buf, int(rate * 0.18))
	return _pack_wav(buf, rate)
