class_name PauseMenu
extends CanvasLayer

signal respawn_requested
signal session_change_requested(map_data: MapData, plane_data: PlaneData)

const RESPAWN_HOLD_SECONDS: float = 0.65

const COL_BG := Color(0.05, 0.07, 0.10, 0.68)
const COL_CARD := Color(0.09, 0.11, 0.14, 0.94)
const COL_SECTION := Color(0.13, 0.16, 0.21, 0.92)
const COL_GOLD := Color(0.85, 0.72, 0.35, 1.0)
const COL_GOLD_DIM := Color(0.85, 0.72, 0.35, 0.45)
const COL_TEXT := Color(0.95, 0.96, 0.98, 1.0)
const COL_MUTED := Color(0.72, 0.77, 0.84, 1.0)
const COL_KEY_BG := Color(0.20, 0.24, 0.30, 1.0)
const COL_PAD_BG := Color(0.18, 0.30, 0.42, 1.0)

var _overlay: ColorRect
var _resume_btn: Button
var _plane_opt: OptionButton
var _map_opt: OptionButton
var _plane_desc: Label

var _respawn_pill: PanelContainer
var _respawn_bar: ProgressBar
var _respawn_hold: float = 0.0
var _respawn_triggered: bool = false

var _planes: Array[PlaneData] = []
var _maps: Array[MapData] = []
var _active_plane: PlaneData = null
var _active_map: MapData = null

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_gamepad_ui_bindings()
	_scan_resources()
	_build_ui()
	_set_paused(false)

# Godot 4 non mappa di default A/Croce su ui_accept e B/Cerchio su ui_cancel
func _ensure_gamepad_ui_bindings() -> void:
	_add_joy_button_to_action("ui_accept", JOY_BUTTON_A)
	_add_joy_button_to_action("ui_cancel", JOY_BUTTON_B)

func _add_joy_button_to_action(action: StringName, btn_idx: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and ev.button_index == btn_idx:
			return
	var joy_ev := InputEventJoypadButton.new()
	joy_ev.button_index = btn_idx
	InputMap.action_add_event(action, joy_ev)

func set_active_session(map_data: MapData, plane_data: PlaneData) -> void:
	_active_map = map_data
	_active_plane = plane_data
	if _active_plane and not _planes.has(_active_plane):
		_planes.append(_active_plane)
	if _active_map and not _maps.has(_active_map):
		_maps.append(_active_map)
	_refresh_selectors()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if get_tree().paused:
		_reset_respawn_hold()
		return

	if Input.is_action_pressed("respawn"):
		if not _respawn_triggered:
			_respawn_hold += delta
			_respawn_pill.visible = true
			_respawn_bar.value = clamp(_respawn_hold / RESPAWN_HOLD_SECONDS, 0.0, 1.0) * 100.0
			if _respawn_hold >= RESPAWN_HOLD_SECONDS:
				_respawn_triggered = true
				_respawn_pill.visible = false
				respawn_requested.emit()
	else:
		_reset_respawn_hold()

func _reset_respawn_hold() -> void:
	_respawn_hold = 0.0
	_respawn_triggered = false
	if _respawn_pill:
		_respawn_pill.visible = false
	if _respawn_bar:
		_respawn_bar.value = 0.0

func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	if _overlay:
		_overlay.visible = paused
	if paused:
		_reset_respawn_hold()
		_refresh_selectors()
		if _resume_btn:
			_resume_btn.grab_focus()

func _scan_resources() -> void:
	_planes.clear()
	_maps.clear()
	_collect_tres("res://aircraft/data", false)
	_collect_tres("res://maps", true)

func _collect_tres(dir_path: String, recursive: bool) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				if recursive:
					_collect_tres(full_path, true)
			else:
				var clean_path: String = full_path.trim_suffix(".remap")
				if clean_path.ends_with(".tres"):
					var res: Resource = load(clean_path)
					if res is PlaneData and not _planes.has(res):
						_planes.append(res)
					elif res is MapData and not _maps.has(res):
						_maps.append(res)
		entry = dir.get_next()
	dir.list_dir_end()

func _refresh_selectors() -> void:
	if not _plane_opt or not _map_opt:
		return

	_plane_opt.clear()
	var sel_plane_idx: int = 0
	for i in range(_planes.size()):
		_plane_opt.add_item(_planes[i].plane_name, i)
		if _planes[i] == _active_plane:
			sel_plane_idx = i
	if _planes.size() > 0:
		_plane_opt.select(sel_plane_idx)
		_update_plane_description(sel_plane_idx)

	_map_opt.clear()
	var sel_map_idx: int = 0
	for i in range(_maps.size()):
		_map_opt.add_item(_maps[i].map_name, i)
		if _maps[i] == _active_map:
			sel_map_idx = i
	if _maps.size() > 0:
		_map_opt.select(sel_map_idx)

func _update_plane_description(idx: int) -> void:
	if _plane_desc and idx >= 0 and idx < _planes.size():
		_plane_desc.text = _planes[idx].description

func _on_apply_session_pressed() -> void:
	var chosen_plane: PlaneData = _planes[_plane_opt.selected] if _plane_opt.selected >= 0 and _plane_opt.selected < _planes.size() else _active_plane
	var chosen_map: MapData = _maps[_map_opt.selected] if _map_opt.selected >= 0 and _map_opt.selected < _maps.size() else _active_map
	_set_paused(false)
	session_change_requested.emit(chosen_map, chosen_plane)

func _on_respawn_btn_pressed() -> void:
	_set_paused(false)
	respawn_requested.emit()

# =========================================================================
# COSTRUZIONE UI (Stile Cozy scuro + oro, navigabile anche con Gamepad)
# =========================================================================
func _build_ui() -> void:
	# 1. Pillola "Tieni premuto per respawn" (visibile solo in volo tenendo premuto R / Select)
	_respawn_pill = PanelContainer.new()
	_respawn_pill.visible = false
	_respawn_pill.add_theme_stylebox_override("panel", _make_box(COL_CARD, COL_GOLD, 2, 10, 14, 10))
	_respawn_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_respawn_pill.offset_left = -165.0
	_respawn_pill.offset_right = 165.0
	_respawn_pill.offset_top = -86.0
	_respawn_pill.offset_bottom = -26.0
	add_child(_respawn_pill)

	var pill_vb := VBoxContainer.new()
	pill_vb.add_theme_constant_override("separation", 6)
	_respawn_pill.add_child(pill_vb)

	var pill_lbl := Label.new()
	pill_lbl.text = "Tieni premuto [R / Select] per respawn..."
	pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill_lbl.add_theme_color_override("font_color", COL_TEXT)
	pill_lbl.add_theme_font_size_override("font_size", 13)
	pill_vb.add_child(pill_lbl)

	_respawn_bar = ProgressBar.new()
	_respawn_bar.min_value = 0.0
	_respawn_bar.max_value = 100.0
	_respawn_bar.show_percentage = false
	_respawn_bar.custom_minimum_size = Vector2(280.0, 10.0)
	_respawn_bar.add_theme_stylebox_override("background", _make_box(Color(0.18, 0.21, 0.26), Color.TRANSPARENT, 0, 5, 0, 0))
	_respawn_bar.add_theme_stylebox_override("fill", _make_box(COL_GOLD, Color.TRANSPARENT, 0, 5, 0, 0))
	pill_vb.add_child(_respawn_bar)

	# 2. Overlay Pausa a schermo intero
	_overlay = ColorRect.new()
	_overlay.color = COL_BG
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(860.0, 510.0)
	card.add_theme_stylebox_override("panel", _make_box(COL_CARD, COL_GOLD, 2, 12, 24, 22))
	center.add_child(card)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 16)
	card.add_child(root_vb)

	# Intestazione
	var header := HBoxContainer.new()
	root_vb.add_child(header)

	var title := Label.new()
	title.text = "COZY PLANES  —  PAUSA"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", COL_GOLD)
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)

	var hint := Label.new()
	hint.text = "Esc / Start per riprendere"
	hint.add_theme_color_override("font_color", COL_MUTED)
	hint.add_theme_font_size_override("font_size", 13)
	header.add_child(hint)

	var sep := HSeparator.new()
	root_vb.add_child(sep)

	# Contenuto a 2 colonne: Menu/Hangar a sinistra, Legenda Grafica a destra
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(cols)

	cols.add_child(_build_left_column())
	cols.add_child(_build_controls_legend())

func _build_left_column() -> Control:
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(310.0, 0.0)
	vb.add_theme_constant_override("separation", 10)

	_resume_btn = _make_button("Riprendi Volo", true)
	_resume_btn.pressed.connect(func(): _set_paused(false))
	vb.add_child(_resume_btn)

	var respawn_btn := _make_button("Ricomincia in Pista")
	respawn_btn.pressed.connect(_on_respawn_btn_pressed)
	vb.add_child(respawn_btn)

	# Box Hangar (Selezione Aereo & Mappa)
	var hangar := PanelContainer.new()
	hangar.add_theme_stylebox_override("panel", _make_box(COL_SECTION, COL_GOLD_DIM, 1, 8, 12, 12))
	vb.add_child(hangar)

	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 8)
	hangar.add_child(hvb)

	var h_title := Label.new()
	h_title.text = "HANGAR & SCENARIO"
	h_title.add_theme_color_override("font_color", COL_GOLD)
	h_title.add_theme_font_size_override("font_size", 13)
	hvb.add_child(h_title)

	var lbl_plane := Label.new()
	lbl_plane.text = "Velivolo"
	lbl_plane.add_theme_color_override("font_color", COL_MUTED)
	lbl_plane.add_theme_font_size_override("font_size", 12)
	hvb.add_child(lbl_plane)

	_plane_opt = OptionButton.new()
	_style_button(_plane_opt, false)
	_plane_opt.item_selected.connect(_update_plane_description)
	hvb.add_child(_plane_opt)

	_plane_desc = Label.new()
	_plane_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plane_desc.add_theme_color_override("font_color", COL_MUTED)
	_plane_desc.add_theme_font_size_override("font_size", 11)
	hvb.add_child(_plane_desc)

	var lbl_map := Label.new()
	lbl_map.text = "Mappa"
	lbl_map.add_theme_color_override("font_color", COL_MUTED)
	lbl_map.add_theme_font_size_override("font_size", 12)
	hvb.add_child(lbl_map)

	_map_opt = OptionButton.new()
	_style_button(_map_opt, false)
	hvb.add_child(_map_opt)

	var apply_btn := _make_button("Applica e Decolla")
	apply_btn.pressed.connect(_on_apply_session_pressed)
	hvb.add_child(apply_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var quit_btn := _make_button("Esci dal Gioco")
	quit_btn.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit_btn)

	return vb

func _build_controls_legend() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_box(COL_SECTION, COL_GOLD_DIM, 1, 8, 16, 14))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "COMANDI DI VOLO"
	title.add_theme_color_override("font_color", COL_GOLD)
	title.add_theme_font_size_override("font_size", 14)
	vb.add_child(title)

	# Intestazione colonne legenda
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)
	hdr.add_child(_make_col_header("Azione", 150.0, true))
	hdr.add_child(_make_col_header("Tastiera", 145.0, false))
	hdr.add_child(_make_col_header("Gamepad", 155.0, false))

	vb.add_child(HSeparator.new())

	var rows: Array = [
		["Beccheggio", "W / S  o  Su / Giù", "Stick Sx (Y)"],
		["Rollio", "A / D  o  Sx / Dx", "Stick Sx (X)"],
		["Timone / Sterzo", "Q / E", "L2 / R2"],
		["Manetta +/-", "Shift / Ctrl", "R1 / L1  o  A / B"],
		["Flap Est. / Ret.", "F / V", "D-Pad Giù / Su"],
		["Carrello Su / Giù", "G", "X / Quadrato"],
		["Freni Ruote", "B  (o Man. 0%)", "Manetta a 0%"],
		["Guarda Intorno", "—", "Stick Dx"],
		["Cambia Visuale", "C  (o Tasto HUD)", "Y / Triangolo  o  R3"],
		["Respawn (tieni)", "R  (0.65 s)", "Select / Back"],
		["Pausa / Hangar", "Esc", "Start / Options"]
	]

	for row in rows:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		vb.add_child(hb)

		var act_lbl := Label.new()
		act_lbl.text = row[0]
		act_lbl.custom_minimum_size = Vector2(150.0, 0.0)
		act_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_lbl.add_theme_color_override("font_color", COL_TEXT)
		act_lbl.add_theme_font_size_override("font_size", 13)
		hb.add_child(act_lbl)

		hb.add_child(_make_badge(row[1], COL_KEY_BG, 145.0))
		hb.add_child(_make_badge(row[2], COL_PAD_BG, 155.0))

	return panel

func _make_col_header(text: String, min_w: float, expand: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(min_w, 0.0)
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", COL_MUTED)
	l.add_theme_font_size_override("font_size", 11)
	return l

func _make_badge(text: String, bg: Color, min_w: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(min_w, 26.0)
	p.add_theme_stylebox_override("panel", _make_box(bg, Color(1.0, 1.0, 1.0, 0.16), 1, 6, 8, 3))
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", COL_TEXT)
	l.add_theme_font_size_override("font_size", 12)
	p.add_child(l)
	return p

func _make_button(label_text: String, primary: bool = false) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_button(btn, primary)
	return btn

func _style_button(btn: BaseButton, primary: bool) -> void:
	var base_bg := Color(0.24, 0.21, 0.12, 1.0) if primary else Color(0.16, 0.19, 0.25, 1.0)
	var hover_bg := Color(0.34, 0.29, 0.15, 1.0) if primary else Color(0.22, 0.27, 0.35, 1.0)
	var border_col := COL_GOLD if primary else Color(0.45, 0.50, 0.58, 0.45)

	btn.add_theme_stylebox_override("normal", _make_box(base_bg, border_col, 1, 7, 12, 6))
	btn.add_theme_stylebox_override("hover", _make_box(hover_bg, COL_GOLD, 1, 7, 12, 6))
	btn.add_theme_stylebox_override("pressed", _make_box(COL_GOLD_DIM, COL_GOLD, 2, 7, 12, 6))
	btn.add_theme_stylebox_override("focus", _make_box(hover_bg, COL_GOLD, 2, 7, 12, 6))
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 14)

func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb
