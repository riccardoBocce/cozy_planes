extends Control
class_name FlightInstruments

var airspeed_ms: float = 0.0
var cruise_speed_ms: float = 26.0
var altitude_msl: float = 0.0
var altitude_agl: float = 0.0
var vert_speed_ms: float = 0.0
var throttle_ratio: float = 0.0
var flap_ratio: float = 0.0
var fuel_ratio: float = 1.0
var is_refueling: bool = false
var pitch_rad: float = 0.0
var roll_rad: float = 0.0
var braking: bool = false
var stall_warn: bool = false

func update_data(speed: float, cruise_spd: float, alt_msl: float, alt_agl: float, vs: float, thr: float, flp: float, fuel: float, refueling: bool, pitch: float, roll: float, is_braking: bool, is_stalling: bool) -> void:
	airspeed_ms = speed
	cruise_speed_ms = max(10.0, cruise_spd)
	altitude_msl = alt_msl
	altitude_agl = alt_agl
	vert_speed_ms = vs
	throttle_ratio = clamp(thr, 0.0, 1.0)
	flap_ratio = clamp(flp, 0.0, 1.0)
	fuel_ratio = clamp(fuel, 0.0, 1.0)
	is_refueling = refueling
	pitch_rad = pitch
	roll_rad = roll
	braking = is_braking
	stall_warn = is_stalling
	queue_redraw()

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var w: float = size.x
	var h: float = size.y

	# Sfondo pannello cruscotto verticale semi-trasparente stile "cozy"
	var bg_rect := Rect2(Vector2.ZERO, Vector2(w, h))
	draw_rect(bg_rect, Color(0.09, 0.11, 0.14, 0.82), true)
	draw_rect(bg_rect, Color(0.85, 0.72, 0.35, 0.50), false, 2.0)

	# 5 strumenti disposti verticalmente sul lato sinistro:
	# 1. Velocità | 2. Assetto | 3. Altitudine | 4. Carburante | 5. Motore (Manetta & Flap)
	var cx: float = w * 0.50
	var r: float = 38.0

	var y_spd: float = 58.0
	var y_att: float = 170.0
	var y_alt: float = 282.0
	var y_fuel: float = 394.0
	var y_thr: float = 506.0

	_draw_airspeed_gauge(font, Vector2(cx, y_spd), r)
	_draw_attitude_indicator(font, Vector2(cx, y_att), r)
	_draw_altimeter_gauge(font, Vector2(cx, y_alt), r)
	_draw_fuel_gauge(font, Vector2(cx, y_fuel), r)
	_draw_throttle_panel(font, Vector2(cx, y_thr), r)

func _draw_bezel(center: Vector2, r: float) -> void:
	draw_circle(center, r + 2.5, Color(0.18, 0.20, 0.24, 1.0))
	draw_circle(center, r, Color(0.07, 0.09, 0.12, 1.0))
	draw_arc(center, r, 0.0, TAU, 40, Color(0.55, 0.60, 0.68, 0.55), 1.5, true)

func _draw_airspeed_gauge(font: Font, c: Vector2, r: float) -> void:
	_draw_bezel(c, r)

	var max_kmh: float = max(140.0, cruise_speed_ms * 3.6 * 1.7)
	var kmh: float = airspeed_ms * 3.6
	var start_a: float = deg_to_rad(135.0)
	var sweep_a: float = deg_to_rad(270.0)

	# Archi colorati: verde (crociera), giallo (alta velocità)
	draw_arc(c, r - 4.0, start_a + sweep_a * 0.22, start_a + sweep_a * 0.75, 20, Color(0.28, 0.78, 0.42, 0.85), 3.0, true)
	draw_arc(c, r - 4.0, start_a + sweep_a * 0.75, start_a + sweep_a * 0.94, 14, Color(0.95, 0.76, 0.20, 0.85), 3.0, true)
	draw_arc(c, r - 4.0, start_a + sweep_a * 0.94, start_a + sweep_a, 8, Color(0.92, 0.26, 0.24, 0.9), 3.5, true)

	# Tacche radiali
	for i in range(9):
		var t: float = float(i) / 8.0
		var a: float = start_a + sweep_a * t
		var p1: Vector2 = c + Vector2(cos(a), sin(a)) * (r - 8.0)
		var p2: Vector2 = c + Vector2(cos(a), sin(a)) * (r - 2.0)
		draw_line(p1, p2, Color(0.85, 0.88, 0.92, 0.8), 1.5)

	# Lancetta
	var ratio: float = clamp(kmh / max_kmh, 0.0, 1.0)
	var needle_a: float = start_a + sweep_a * ratio
	var tip: Vector2 = c + Vector2(cos(needle_a), sin(needle_a)) * (r - 7.0)
	var needle_col: Color = Color(1.0, 0.35, 0.30) if stall_warn else Color(0.98, 0.96, 0.90)
	draw_line(c, tip, needle_col, 2.0, true)
	draw_circle(c, 3.5, Color(0.85, 0.72, 0.35))

	# Testo digitale
	draw_string(font, Vector2(c.x - 45.0, c.y + r * 0.52), "%d km/h" % int(round(kmh)), HORIZONTAL_ALIGNMENT_CENTER, 90.0, 11, Color.WHITE)
	draw_string(font, Vector2(c.x - 45.0, c.y - r - 4.0), "VELOCITÀ", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(0.80, 0.85, 0.90))

func _draw_attitude_indicator(font: Font, c: Vector2, r: float) -> void:
	_draw_bezel(c, r)

	# Sfera orizzonte artificiale
	var inner_r: float = r - 2.5
	var pitch_px: float = clamp(rad_to_deg(pitch_rad) * 1.2, -inner_r * 0.85, inner_r * 0.85)
	var steps: int = 20
	var sky_col := Color(0.20, 0.52, 0.86, 0.92)
	var gnd_col := Color(0.50, 0.34, 0.18, 0.92)
	var cos_r: float = cos(-roll_rad)
	var sin_r: float = sin(-roll_rad)

	for s in range(-steps, steps):
		var y0: float = (float(s) / float(steps)) * inner_r
		var y1: float = (float(s + 1) / float(steps)) * inner_r
		var ym: float = 0.5 * (y0 + y1)
		var half_w: float = sqrt(max(0.0, inner_r * inner_r - ym * ym))
		if half_w < 1.0:
			continue
		var col: Color = sky_col if ym < pitch_px else gnd_col
		var p_left_loc := Vector2(-half_w, ym)
		var p_right_loc := Vector2(half_w, ym)
		var p_left: Vector2 = c + Vector2(p_left_loc.x * cos_r - p_left_loc.y * sin_r, p_left_loc.x * sin_r + p_left_loc.y * cos_r)
		var p_right: Vector2 = c + Vector2(p_right_loc.x * cos_r - p_right_loc.y * sin_r, p_right_loc.x * sin_r + p_right_loc.y * cos_r)
		draw_line(p_left, p_right, col, (inner_r / float(steps)) * 2.2)

	# Linea bianca dell'orizzonte
	var h_half: float = sqrt(max(0.0, inner_r * inner_r - pitch_px * pitch_px))
	if h_half > 2.0:
		var hl := Vector2(-h_half, pitch_px)
		var hr := Vector2(h_half, pitch_px)
		var p1: Vector2 = c + Vector2(hl.x * cos_r - hl.y * sin_r, hl.x * sin_r + hl.y * cos_r)
		var p2: Vector2 = c + Vector2(hr.x * cos_r - hr.y * sin_r, hr.x * sin_r + hr.y * cos_r)
		draw_line(p1, p2, Color(0.96, 0.98, 1.0, 0.95), 2.0, true)

	# Tacche di riferimento Pitch (+10° / -10°)
	for deg_tick in [-15.0, 15.0]:
		var ty: float = pitch_px - deg_tick * 1.2
		if abs(ty) < inner_r * 0.78:
			var tl := Vector2(-8.0, ty)
			var tr := Vector2(8.0, ty)
			var q1: Vector2 = c + Vector2(tl.x * cos_r - tl.y * sin_r, tl.x * sin_r + tl.y * cos_r)
			var q2: Vector2 = c + Vector2(tr.x * cos_r - tr.y * sin_r, tr.x * sin_r + tr.y * cos_r)
			draw_line(q1, q2, Color(1.0, 1.0, 1.0, 0.75), 1.5, true)

	# Sagoma fissa gialla dell'aereo al centro
	var plane_col := Color(0.98, 0.80, 0.16)
	draw_line(c + Vector2(-15.0, 0.0), c + Vector2(-4.0, 0.0), plane_col, 2.5, true)
	draw_line(c + Vector2(4.0, 0.0), c + Vector2(15.0, 0.0), plane_col, 2.5, true)
	draw_line(c + Vector2(-4.0, 0.0), c + Vector2(0.0, 3.5), plane_col, 2.0, true)
	draw_line(c + Vector2(4.0, 0.0), c + Vector2(0.0, 3.5), plane_col, 2.0, true)
	draw_circle(c, 2.0, plane_col)

	draw_arc(c, r, 0.0, TAU, 40, Color(0.75, 0.80, 0.88, 0.75), 1.5, true)
	draw_string(font, Vector2(c.x - 45.0, c.y - r - 4.0), "ASSETTO", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(0.80, 0.85, 0.90))

func _draw_altimeter_gauge(font: Font, c: Vector2, r: float) -> void:
	_draw_bezel(c, r)

	# Lancetta altimetro assoluto MSL (1 giro completo ogni 100 metri di quota)
	var frac: float = fmod(max(0.0, altitude_msl), 100.0) / 100.0
	var a: float = -PI * 0.5 + frac * TAU
	for i in range(10):
		var ta: float = -PI * 0.5 + (float(i) / 10.0) * TAU
		var p1: Vector2 = c + Vector2(cos(ta), sin(ta)) * (r - 8.0)
		var p2: Vector2 = c + Vector2(cos(ta), sin(ta)) * (r - 2.0)
		draw_line(p1, p2, Color(0.85, 0.88, 0.92, 0.75), 1.5)

	var tip: Vector2 = c + Vector2(cos(a), sin(a)) * (r - 8.0)
	draw_line(c, tip, Color(0.45, 0.88, 1.0), 2.0, true)
	draw_circle(c, 3.5, Color(0.85, 0.72, 0.35))

	# Testo Altitudine Assoluta (MSL) e Variometro V/S
	draw_string(font, Vector2(c.x - 45.0, c.y + r * 0.38), "%d m" % int(round(altitude_msl)), HORIZONTAL_ALIGNMENT_CENTER, 90.0, 12, Color.WHITE)
	var vs_col: Color = Color(0.45, 0.92, 0.55) if vert_speed_ms >= -0.5 else Color(1.0, 0.58, 0.30)
	draw_string(font, Vector2(c.x - 45.0, c.y + r * 0.68), "V/S %+.1f" % vert_speed_ms, HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, vs_col)
	draw_string(font, Vector2(c.x - 45.0, c.y - r - 4.0), "ALTITUDINE", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(0.80, 0.85, 0.90))

func _draw_fuel_gauge(font: Font, c: Vector2, r: float) -> void:
	_draw_bezel(c, r)

	var start_a: float = deg_to_rad(140.0)
	var sweep_a: float = deg_to_rad(260.0)

	# Archi di riferimento: rosso (riserva 0-20%), verde/giallo (normale 20-100%)
	draw_arc(c, r - 4.0, start_a, start_a + sweep_a * 0.20, 10, Color(0.92, 0.26, 0.24, 0.85), 3.0, true)
	draw_arc(c, r - 4.0, start_a + sweep_a * 0.20, start_a + sweep_a, 24, Color(0.28, 0.78, 0.42, 0.85), 3.0, true)

	# Tacche radiali con lettere E, 1/2, F
	for i in range(5):
		var t: float = float(i) / 4.0
		var a: float = start_a + sweep_a * t
		var p1: Vector2 = c + Vector2(cos(a), sin(a)) * (r - 8.0)
		var p2: Vector2 = c + Vector2(cos(a), sin(a)) * (r - 2.0)
		draw_line(p1, p2, Color(0.85, 0.88, 0.92, 0.75), 1.5)

	# Etichette E e F
	draw_string(font, c + Vector2(-r * 0.65, r * 0.42), "E", HORIZONTAL_ALIGNMENT_CENTER, 14.0, 10, Color(0.92, 0.35, 0.35))
	draw_string(font, c + Vector2(r * 0.45, r * 0.42), "F", HORIZONTAL_ALIGNMENT_CENTER, 14.0, 10, Color(0.45, 0.90, 0.55))

	# Lancetta del carburante
	var needle_a: float = start_a + sweep_a * fuel_ratio
	var tip: Vector2 = c + Vector2(cos(needle_a), sin(needle_a)) * (r - 7.0)
	var needle_col: Color = Color(1.0, 0.35, 0.30) if fuel_ratio < 0.20 else Color(0.98, 0.96, 0.90)
	draw_line(c, tip, needle_col, 2.0, true)
	draw_circle(c, 3.5, Color(0.85, 0.72, 0.35))

	# Testo percentuale / stato
	var fuel_pct: int = int(round(fuel_ratio * 100.0))
	if is_refueling:
		draw_string(font, Vector2(c.x - 45.0, c.y + r * 0.50), "+CARICA+", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(0.35, 0.95, 0.45))
	elif fuel_ratio < 0.20:
		draw_string(font, Vector2(c.x - 45.0, c.y + r * 0.50), "[RISERVA]", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(1.0, 0.35, 0.30))
	else:
		draw_string(font, Vector2(c.x - 45.0, c.y + r * 0.52), "%d%%" % fuel_pct, HORIZONTAL_ALIGNMENT_CENTER, 90.0, 11, Color.WHITE)

	draw_string(font, Vector2(c.x - 45.0, c.y - r - 4.0), "CARBURANTE", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(0.80, 0.85, 0.90))

func _draw_throttle_panel(font: Font, c: Vector2, r: float) -> void:
	var bar_w: float = 16.0
	var bar_h: float = 62.0
	var top_y: float = c.y - bar_h * 0.5 - 2.0

	# Barra Manetta verticale (sinistra)
	var thr_x: float = c.x - 22.0
	var thr_bg := Rect2(thr_x, top_y, bar_w, bar_h)
	draw_rect(thr_bg, Color(0.06, 0.08, 0.10, 1.0), true)
	var fill_h: float = bar_h * throttle_ratio
	var thr_col: Color = Color(0.28, 0.80, 0.45).lerp(Color(0.96, 0.42, 0.20), max(0.0, (throttle_ratio - 0.65) / 0.35))
	draw_rect(Rect2(thr_x + 1.5, top_y + bar_h - fill_h, bar_w - 3.0, fill_h), thr_col, true)
	draw_rect(thr_bg, Color(0.65, 0.70, 0.78, 0.6), false, 1.5)
	draw_string(font, Vector2(thr_x - 6.0, top_y - 4.0), "MAN", HORIZONTAL_ALIGNMENT_CENTER, 28.0, 9, Color(0.80, 0.85, 0.90))
	draw_string(font, Vector2(thr_x - 6.0, top_y + bar_h + 12.0), "%d%%" % int(round(throttle_ratio * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 10, Color.WHITE)

	# Barra Flap verticale (destra)
	var flp_x: float = c.x + 6.0
	var flp_bg := Rect2(flp_x, top_y, bar_w * 0.85, bar_h)
	draw_rect(flp_bg, Color(0.06, 0.08, 0.10, 1.0), true)
	var flp_h: float = bar_h * flap_ratio
	draw_rect(Rect2(flp_x + 1.5, top_y + bar_h - flp_h, bar_w * 0.85 - 3.0, flp_h), Color(0.92, 0.58, 0.16), true)
	draw_rect(flp_bg, Color(0.65, 0.70, 0.78, 0.6), false, 1.5)
	draw_string(font, Vector2(flp_x - 6.0, top_y - 4.0), "FLP", HORIZONTAL_ALIGNMENT_CENTER, 26.0, 9, Color(0.80, 0.85, 0.90))
	draw_string(font, Vector2(flp_x - 6.0, top_y + bar_h + 12.0), "%d%%" % int(round(flap_ratio * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, 26.0, 10, Color.WHITE)

	draw_string(font, Vector2(c.x - 45.0, top_y - 18.0), "MOTORE", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 10, Color(0.80, 0.85, 0.90))

	if braking:
		draw_string(font, Vector2(c.x - 35.0, top_y + bar_h * 0.5 - 5.0), "[FRENI]", HORIZONTAL_ALIGNMENT_CENTER, 70.0, 10, Color(1.0, 0.35, 0.30))
