class_name FlightFoleyAudio
extends Node

# Audio procedurale per carrello e sospensioni legato alle singole corse dell'ammortizzatore.
# - Ogni corsa di compressione o estensione reale dello stelo sotto carico emette un breve
#   "gnic" secco (vecchia sospensione che vuole un po' d'olio, discreto), sincronizzato 1:1
#   col molleggio fisico (niente ronzio continuo né loop fisso).
# - Thump sordo e discreto al touchdown / finecorsa / urto strutturale.
# Costo in volo: ~0 ms/frame.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 5
const WIND_BUS_NAME: String = "FlightWind"

static var _wav_cache: Dictionary = {}

var _wind_player: AudioStreamPlayer
var _whistle_player: AudioStreamPlayer
var _wind_lowpass: AudioEffectLowPassFilter
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _last_strut_dir: int = 0
var _smooth_wind_level: float = 0.0
var _smooth_wind_cutoff: float = 420.0
var _smooth_whistle_level: float = 0.0
var _cooldowns: Dictionary = {
	"gnic": 0.0,
	"thump": 0.0,
	"impact": 0.0
}

func _ready() -> void:
	_setup_wind_bus()
	_ensure_baked_wavs()

	_wind_player = AudioStreamPlayer.new()
	_wind_player.stream = _wav_cache["wind_loop"]
	_wind_player.bus = WIND_BUS_NAME
	_wind_player.volume_db = -80.0
	add_child(_wind_player)
	_wind_player.play()

	_whistle_player = AudioStreamPlayer.new()
	_whistle_player.stream = _wav_cache["wind_whistle_loop"]
	_whistle_player.bus = WIND_BUS_NAME
	_whistle_player.volume_db = -80.0
	add_child(_whistle_player)
	_whistle_player.play()

	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func _process(delta: float) -> void:
	for key in _cooldowns.keys():
		if _cooldowns[key] > 0.0:
			_cooldowns[key] = max(0.0, _cooldowns[key] - delta)

# Flusso d'aria / vento + fischio aerodinamico in manovre estreme (scivolata/sideslip, alto AoA, picchiata)
func update_airflow(
	delta: float,
	airspeed: float,
	cruise_speed: float,
	aoa_deg: float,
	stall_intensity: float,
	slip_ratio: float = 0.0,
	ang_speed: float = 0.0
) -> void:
	var spd_ratio: float = clamp(airspeed / max(10.0, cruise_speed), 0.0, 2.0)
	var air_presence: float = clamp((airspeed - 5.0) / max(8.0, cruise_speed * 0.75), 0.0, 1.0)

	# Contributi delle manovre estreme (trasversale/sideslip, alto AoA, rotazioni rapide, stallo)
	var slip_drive: float = clamp((slip_ratio - 0.10) / 0.45, 0.0, 1.0)
	var aoa_drive: float = clamp((abs(aoa_deg) - 7.0) / 14.0, 0.0, 1.0)
	var turn_drive: float = clamp((ang_speed - 0.5) / 2.2, 0.0, 0.7)
	var extreme_load: float = clamp(slip_drive * 1.15 + aoa_drive * 0.65 + turn_drive * 0.45 + stall_intensity * 0.5, 0.0, 1.35) * air_presence

	# 1. Soffio d'aria principale (caldo in crociera, si gonfia e si apre molto in scivolata o picchiata)
	var base_drive: float = clamp((airspeed - 4.0) / max(8.0, cruise_speed * 1.1), 0.0, 1.4)
	var target_level: float = clamp(base_drive * base_drive * 0.55 + extreme_load * 0.65, 0.0, 1.35)
	_smooth_wind_level = move_toward(_smooth_wind_level, target_level, 3.8 * delta)

	var target_cutoff: float = lerp(340.0, 2750.0, clamp(spd_ratio * 0.45 + extreme_load * 0.65, 0.0, 1.0))
	_smooth_wind_cutoff = move_toward(_smooth_wind_cutoff, target_cutoff, 2200.0 * delta)

	_wind_player.pitch_scale = clamp(lerp(0.76, 1.34, clamp(spd_ratio * 0.65 + slip_drive * 0.25, 0.0, 1.0)), 0.7, 1.45)
	if _wind_lowpass:
		_wind_lowpass.cutoff_hz = _smooth_wind_cutoff

	if _smooth_wind_level <= 0.004:
		_wind_player.volume_db = -80.0
	else:
		_wind_player.volume_db = lerp(-34.0, -6.5, clamp(sqrt(_smooth_wind_level * 0.74), 0.0, 1.0))

	# 2. Fischio aerodinamico sui montanti/fusoliera (silenzioso in crociera dritta; emerge in sideslip, alto AoA o picchiata)
	var dive_drive: float = clamp((spd_ratio - 1.18) / 0.55, 0.0, 0.75)
	var target_whistle: float = clamp((slip_drive * 1.05 + aoa_drive * 0.55 + dive_drive) * air_presence, 0.0, 1.0)
	var w_rate: float = 4.5 if target_whistle > _smooth_whistle_level else 3.2
	_smooth_whistle_level = move_toward(_smooth_whistle_level, target_whistle, w_rate * delta)

	_whistle_player.pitch_scale = clamp(lerp(0.78, 1.42, clamp(spd_ratio * 0.65 + slip_drive * 0.20, 0.0, 1.0)), 0.72, 1.55)
	if _smooth_whistle_level <= 0.01:
		_whistle_player.volume_db = -80.0
	else:
		_whistle_player.volume_db = lerp(-32.0, -11.5, _smooth_whistle_level)

# Chiamato ogni tick fisico con la velocità firmata dello stelo (<0 compressione, >0 estensione)
func update_suspension(_delta: float, strut_vel: float, gear_load_norm: float) -> void:
	var abs_vel: float = abs(strut_vel)
	if gear_load_norm < 0.08 or abs_vel < 0.24:
		if abs_vel < 0.10:
			_last_strut_dir = 0
		return

	var dir: int = -1 if strut_vel < 0.0 else 1
	# Scatta un breve "gnic" ad ogni nuova corsa (compressione o estensione) della sospensione
	if dir != _last_strut_dir and _cooldowns["gnic"] <= 0.0:
		_last_strut_dir = dir
		var intensity: float = clamp((abs_vel - 0.24) / 2.2, 0.0, 1.0)
		var wav: AudioStreamWAV = _wav_cache["gnic_down"] if dir < 0 else _wav_cache["gnic_up"]
		var vol_db: float = lerp(-24.0, -11.5, sqrt(intensity))
		var pitch: float = lerp(0.92, 1.12, intensity) * randf_range(0.95, 1.05)
		_play_one_shot(wav, vol_db, pitch)
		_cooldowns["gnic"] = 0.13

func play_touchdown(sink_speed: float, _ground_speed: float, is_aux_wheel: bool = false) -> void:
	if _cooldowns["thump"] > 0.0:
		return
	var impact_norm: float = clamp((sink_speed - 0.30) / 3.2, 0.0, 1.0)
	var wheel_pitch: float = (1.14 if is_aux_wheel else 1.0) * randf_range(0.92, 1.08)
	var thump_db: float = lerp(-21.0, -7.5, impact_norm)
	_play_one_shot(_wav_cache["suspension_thump"], thump_db, wheel_pitch)
	_cooldowns["thump"] = 0.10

func play_suspension_bottom_out(excess: float) -> void:
	if _cooldowns["impact"] > 0.0:
		return
	var intensity: float = clamp(excess * 4.5, 0.2, 1.0)
	_play_one_shot(_wav_cache["hard_impact"], lerp(-13.0, -4.0, intensity), randf_range(0.88, 1.04))
	_cooldowns["impact"] = 0.28

func play_structural_impact(penetration: float) -> void:
	if _cooldowns["impact"] > 0.0:
		return
	var intensity: float = clamp(penetration * 6.0, 0.25, 1.0)
	_play_one_shot(_wav_cache["hard_impact"], lerp(-14.0, -4.5, intensity), randf_range(0.76, 0.96))
	_cooldowns["impact"] = 0.26

func play_gear_toggle(extending: bool) -> void:
	var pitch: float = 0.94 if extending else 1.08
	_play_one_shot(_wav_cache["gear_hydraulic"], -13.0, pitch)

func play_gear_lock(deployed: bool) -> void:
	var pitch: float = 0.96 if deployed else 1.12
	_play_one_shot(_wav_cache["gear_lock"], -10.5, pitch)

func _play_one_shot(wav: AudioStreamWAV, vol_db: float, pitch: float) -> void:
	if _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	p.stop()
	p.stream = wav
	p.volume_db = vol_db
	p.pitch_scale = clamp(pitch, 0.5, 1.8)
	p.play()

func _setup_wind_bus() -> void:
	var bus_idx: int = AudioServer.get_bus_index(WIND_BUS_NAME)
	if bus_idx == -1:
		bus_idx = AudioServer.bus_count
		AudioServer.add_bus(bus_idx)
		AudioServer.set_bus_name(bus_idx, WIND_BUS_NAME)
		AudioServer.set_bus_send(bus_idx, "Master")

		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 420.0
		lpf.resonance = 0.50
		AudioServer.add_bus_effect(bus_idx, lpf)
		_wind_lowpass = lpf
		return

	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var fx := AudioServer.get_bus_effect(bus_idx, i)
		if fx is AudioEffectLowPassFilter:
			_wind_lowpass = fx
			return

func _ensure_baked_wavs() -> void:
	if not _wav_cache.is_empty():
		return
	_wav_cache["wind_loop"] = _bake_airflow_loop(3.7, 92001)
	_wav_cache["wind_whistle_loop"] = _bake_aero_whistle_loop(3.1, 92002)
	# "gnic" in compressione (leggero glide ascendente) e "gnec" in estensione (leggero glide discendente)
	_wav_cache["gnic_down"] = _bake_gnic_stroke(0.13, 1120.0, 1460.0, 91001)
	_wav_cache["gnic_up"] = _bake_gnic_stroke(0.11, 1340.0, 1040.0, 91002)
	_wav_cache["suspension_thump"] = _bake_muffled_thump(0.16, 82.0, 82002)
	_wav_cache["hard_impact"] = _bake_hard_impact(0.28, 83003)
	_wav_cache["gear_hydraulic"] = _bake_gear_hydraulic(0.85, 84001)
	_wav_cache["gear_lock"] = _bake_gear_lock(0.14, 84002)

# Loop seamless di fischio/ululato aerodinamico (aria attraverso montanti alari e cabina in scivolata/picchiata):
# 2 risonatori passa-banda stretti eccitati da flusso d'aria stocastico (arioso e naturale, mai tono sintetico)
func _bake_aero_whistle_loop(duration: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var bp1: float = 0.0
	var lp1: float = 0.0
	var bp2: float = 0.0
	var lp2: float = 0.0
	var air_lp: float = 0.0

	for i in range(n):
		var u: float = float(i) * inv_n
		var white: float = rng.randf_range(-1.0, 1.0)
		air_lp = lerp(air_lp, white, 0.25)

		# Leggera modulazione lenta (vortici d'aria che oscillano naturalmente)
		var drift: float = 1.0 + 0.045 * sin(TAU * u * 2.0) + 0.025 * cos(TAU * u * 5.0)
		var f1: float = 590.0 * drift
		var f2: float = 1140.0 * (2.0 - drift)

		var g1: float = min(0.80, 2.0 * sin(PI * f1 * inv_rate))
		var g2: float = min(0.80, 2.0 * sin(PI * f2 * inv_rate))

		var hp1: float = air_lp - lp1 - 0.045 * bp1
		bp1 += g1 * hp1
		lp1 += g1 * bp1

		var hp2: float = air_lp - lp2 - 0.055 * bp2
		bp2 += g2 * hp2
		lp2 += g2 * bp2

		var howl: float = bp1 * 0.26 + bp2 * 0.16
		buf[i] = clamp(tanh(howl * 1.4), -0.92, 0.92)

	var fade: int = mini(int(float(SAMPLE_RATE) * 0.20), n / 4)
	for i in range(fade):
		var t: float = float(i) / float(fade)
		var tail_idx: int = n - fade + i
		buf[i] = buf[tail_idx] * cos(t * PI * 0.5) + buf[i] * sin(t * PI * 0.5)

	return _pack_wav(buf, SAMPLE_RATE, true)

# Loop seamless di aria calda/vento (rumore rosa 3 bande + corpo grave morbido, zero fruscio tagliente)
func _bake_airflow_loop(duration: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var b0: float = 0.0
	var b1: float = 0.0
	var b2: float = 0.0
	var sub_lp: float = 0.0
	var smooth_lp: float = 0.0
	var inv_n: float = 1.0 / float(n)

	for i in range(n):
		var u: float = float(i) * inv_n
		var white: float = rng.randf_range(-1.0, 1.0)

		# Spettro 1/f (rumore rosa) per aria naturale + soffio grave
		b0 = 0.996 * b0 + white * 0.032
		b1 = 0.982 * b1 + white * 0.035
		b2 = 0.940 * b2 + white * 0.045
		var pink: float = b0 + b1 + b2
		sub_lp = lerp(sub_lp, white, 0.028)

		# Leggerissimo respiro naturale del vento (cicli interi sul loop per giunzione perfetta)
		var gust: float = 0.88 + 0.12 * sin(TAU * u * 2.0) * cos(TAU * u * 3.0)
		var raw: float = (pink * 0.72 + sub_lp * 1.45) * gust
		smooth_lp = lerp(smooth_lp, raw, 0.28)
		buf[i] = clamp(tanh(smooth_lp * 0.95), -0.92, 0.92)

	var fade: int = mini(int(float(SAMPLE_RATE) * 0.22), n / 4)
	for i in range(fade):
		var t: float = float(i) / float(fade)
		var tail_idx: int = n - fade + i
		buf[i] = buf[tail_idx] * cos(t * PI * 0.5) + buf[i] * sin(t * PI * 0.5)

	return _pack_wav(buf, SAMPLE_RATE, true)

# Singolo "gnic" secco da vecchia sospensione:
# micro-impulsi stick-slip rapidi (~105 Hz) filtrati attraverso una formante nasale/metallica
# (1.1-1.45 kHz) + lieve corpo (620 Hz) e chiusura netta finale.
func _bake_gnic_stroke(duration: float, f_start: float, f_end: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var slip_phase: float = 0.0
	var bp_hi: float = 0.0
	var lp_hi: float = 0.0
	var bp_mid: float = 0.0
	var lp_mid: float = 0.0

	for i in range(n):
		var t: float = float(i) * inv_rate
		var u: float = t / duration

		# Inviluppo netto da "gnic": sale in 15 ms, tiene un attimo, si tronca secco
		var attack: float = min(1.0, u / 0.12)
		var release: float = min(1.0, (1.0 - u) / 0.18)
		var env: float = attack * release

		# Treno stick-slip stretto (~95-125 Hz) che dà la grana ruvida del "gn-" senza fare "roug"
		var slip_hz: float = lerp(95.0, 125.0, u)
		slip_phase += slip_hz * inv_rate
		var impulse: float = 0.0
		if slip_phase >= 1.0:
			slip_phase -= 1.0
			impulse = rng.randf_range(0.75, 1.0)
		var excite: float = (impulse + rng.randf_range(-0.18, 0.18)) * env

		# Formante principale "ii" (1.1-1.45 kHz, Q medio-alto ~22) + corpo nasale "gn" (~620 Hz)
		var f_hi: float = lerp(f_start, f_end, pow(u, 0.75))
		var f_mid: float = f_hi * 0.52

		var g_hi: float = min(0.82, 2.0 * sin(PI * f_hi * inv_rate))
		var g_mid: float = min(0.75, 2.0 * sin(PI * f_mid * inv_rate))

		var hp_hi: float = excite - lp_hi - 0.045 * bp_hi
		bp_hi += g_hi * hp_hi
		lp_hi += g_hi * bp_hi

		var hp_mid: float = excite - lp_mid - 0.095 * bp_mid
		bp_mid += g_mid * hp_mid
		lp_mid += g_mid * bp_mid

		var sample: float = bp_hi * 0.34 + bp_mid * 0.16
		buf[i] = clamp(tanh(sample * 1.5), -0.94, 0.94)

	return _pack_wav(buf, SAMPLE_RATE)

# Colpo sordo e discreto pneumatico/telaio (solo rumore filtrato passa-basso)
func _bake_muffled_thump(duration: float, cutoff_hz: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var bp: float = 0.0
	var lp: float = 0.0
	var g: float = min(0.55, 2.0 * sin(PI * cutoff_hz * inv_rate))

	for i in range(n):
		var t: float = float(i) * inv_rate
		var env: float = min(1.0, t / 0.005) * exp(-t * 28.0)
		var excite: float = rng.randf_range(-1.0, 1.0) * env

		var hp: float = excite - lp - 0.55 * bp
		bp += g * hp
		lp += g * bp

		buf[i] = clamp(tanh((lp * 2.6 + bp * 0.6) * 1.5), -0.94, 0.94)

	return _pack_wav(buf, SAMPLE_RATE)

# Urto pesante (finecorsa sospensione o contatto strutturale)
func _bake_hard_impact(duration: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var lp_low: float = 0.0
	var bp_low: float = 0.0
	var lp_met: float = 0.0
	var bp_met: float = 0.0
	var g_low: float = min(0.5, 2.0 * sin(PI * 72.0 * inv_rate))
	var g_met: float = min(0.65, 2.0 * sin(PI * 340.0 * inv_rate))

	for i in range(n):
		var t: float = float(i) * inv_rate
		var env_low: float = min(1.0, t / 0.003) * exp(-t * 16.0)
		var env_met: float = min(1.0, t / 0.002) * exp(-t * 30.0)

		var w: float = rng.randf_range(-1.0, 1.0)
		var hp_low: float = w * env_low - lp_low - 0.45 * bp_low
		bp_low += g_low * hp_low
		lp_low += g_low * bp_low

		var hp_met: float = w * env_met - lp_met - 0.16 * bp_met
		bp_met += g_met * hp_met
		lp_met += g_met * bp_met

		var sample: float = lp_low * 3.0 + bp_met * 0.55
		buf[i] = clamp(tanh(sample * 1.65), -0.95, 0.95)

	return _pack_wav(buf, SAMPLE_RATE)

# Sibilo/ronzio idraulico discreto per l'azionamento del carrello retraibile
func _bake_gear_hydraulic(duration: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var bp: float = 0.0
	var lp: float = 0.0
	var phase: float = 0.0

	for i in range(n):
		var t: float = float(i) * inv_rate
		var u: float = t / duration
		var env: float = min(1.0, u / 0.10) * min(1.0, (1.0 - u) / 0.22)

		var whine_hz: float = lerp(210.0, 260.0, u)
		phase += TAU * whine_hz * inv_rate
		var motor: float = (sin(phase) * 0.45 + sin(phase * 2.0) * 0.22) * env

		var g: float = min(0.65, 2.0 * sin(PI * 480.0 * inv_rate))
		var hiss_in: float = rng.randf_range(-1.0, 1.0) * env
		var hp: float = hiss_in - lp - 0.35 * bp
		bp += g * hp
		lp += g * bp

		buf[i] = clamp(tanh((motor * 0.55 + bp * 0.65) * 1.1), -0.92, 0.92)

	return _pack_wav(buf, SAMPLE_RATE)

# Clunk meccanico secco di aggancio/blocco carrello a fine corsa
func _bake_gear_lock(duration: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(round(duration * float(SAMPLE_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var inv_rate: float = 1.0 / float(SAMPLE_RATE)
	var lp: float = 0.0
	var bp: float = 0.0
	var g_low: float = min(0.55, 2.0 * sin(PI * 135.0 * inv_rate))

	for i in range(n):
		var t: float = float(i) * inv_rate
		var env: float = min(1.0, t / 0.002) * exp(-t * 32.0)
		var click: float = sin(TAU * 720.0 * t) * exp(-t * 65.0) * 0.45
		var hp: float = rng.randf_range(-1.0, 1.0) * env - lp - 0.30 * bp
		bp += g_low * hp
		lp += g_low * bp

		buf[i] = clamp(tanh((lp * 2.2 + bp * 0.7 + click) * 1.4), -0.94, 0.94)

	return _pack_wav(buf, SAMPLE_RATE)

func _pack_wav(samples: PackedFloat32Array, mix_rate: int, loop: bool = false) -> AudioStreamWAV:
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
