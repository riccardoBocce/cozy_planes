class_name FlightHUD
extends CanvasLayer

@onready var instruments: FlightInstruments = $FlightInstruments

var _plane: Node = null
var _camera_btn: Button = null
var _gear_btn: Button = null

func _ready() -> void:
	_build_camera_button()
	_build_gear_button()

func _build_camera_button() -> void:
	_camera_btn = Button.new()
	_camera_btn.name = "CameraToggleButton"
	_camera_btn.focus_mode = Control.FOCUS_NONE
	_camera_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_camera_btn.offset_left = -212.0
	_camera_btn.offset_right = -16.0
	_camera_btn.offset_top = 16.0
	_camera_btn.offset_bottom = 54.0
	_camera_btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
	_camera_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_camera_btn.add_theme_font_size_override("font_size", 13)
	_camera_btn.add_theme_stylebox_override("normal", _make_btn_box(Color(0.09, 0.11, 0.14, 0.84), Color(0.85, 0.72, 0.35, 0.60), 1))
	_camera_btn.add_theme_stylebox_override("hover", _make_btn_box(Color(0.16, 0.20, 0.26, 0.92), Color(0.85, 0.72, 0.35, 1.0), 2))
	_camera_btn.add_theme_stylebox_override("pressed", _make_btn_box(Color(0.24, 0.21, 0.12, 0.95), Color(0.85, 0.72, 0.35, 1.0), 2))
	_camera_btn.pressed.connect(_on_camera_button_pressed)
	add_child(_camera_btn)
	_update_camera_button_label(false)

func _build_gear_button() -> void:
	_gear_btn = Button.new()
	_gear_btn.name = "GearToggleButton"
	_gear_btn.focus_mode = Control.FOCUS_NONE
	_gear_btn.visible = false
	_gear_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gear_btn.offset_left = -212.0
	_gear_btn.offset_right = -16.0
	_gear_btn.offset_top = 62.0
	_gear_btn.offset_bottom = 100.0
	_gear_btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
	_gear_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_gear_btn.add_theme_font_size_override("font_size", 13)
	_gear_btn.add_theme_stylebox_override("normal", _make_btn_box(Color(0.09, 0.11, 0.14, 0.84), Color(0.35, 0.82, 0.48, 0.65), 1))
	_gear_btn.add_theme_stylebox_override("hover", _make_btn_box(Color(0.16, 0.20, 0.26, 0.92), Color(0.85, 0.72, 0.35, 1.0), 2))
	_gear_btn.add_theme_stylebox_override("pressed", _make_btn_box(Color(0.24, 0.21, 0.12, 0.95), Color(0.85, 0.72, 0.35, 1.0), 2))
	_gear_btn.pressed.connect(_on_gear_button_pressed)
	add_child(_gear_btn)
	_update_gear_button(true, 1.0)

func _make_btn_box(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _on_camera_button_pressed() -> void:
	if is_instance_valid(_plane) and _plane.has_method("toggle_camera_mode"):
		_plane.toggle_camera_mode()

func _on_gear_button_pressed() -> void:
	if is_instance_valid(_plane) and _plane.has_method("toggle_gear"):
		_plane.toggle_gear()

func _update_camera_button_label(is_first_person: bool) -> void:
	if _camera_btn:
		_camera_btn.text = "Visuale: Cockpit  [C]" if is_first_person else "Visuale: Esterna  [C]"

func _update_gear_button(deployed: bool, progress: float) -> void:
	if not _gear_btn:
		return
	var in_transit: bool = (progress > 0.01 and progress < 0.99)
	if in_transit:
		_gear_btn.text = "Carrello: TRANSITO  [%d%%]" % int(round(progress * 100.0))
		_gear_btn.add_theme_color_override("font_color", Color(0.98, 0.78, 0.28, 1.0))
	elif deployed:
		_gear_btn.text = "Carrello: GIÙ  [G / X]"
		_gear_btn.add_theme_color_override("font_color", Color(0.45, 0.92, 0.56, 1.0))
	else:
		_gear_btn.text = "Carrello: SU  [G / X]"
		_gear_btn.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94, 1.0))

func set_plane(plane: Node) -> void:
	if is_instance_valid(_plane):
		if _plane.has_signal("telemetry_updated") and _plane.telemetry_updated.is_connected(_on_telemetry_updated):
			_plane.telemetry_updated.disconnect(_on_telemetry_updated)
		if _plane.has_signal("camera_mode_changed") and _plane.camera_mode_changed.is_connected(_on_camera_mode_changed):
			_plane.camera_mode_changed.disconnect(_on_camera_mode_changed)
		if _plane.has_signal("gear_state_changed") and _plane.gear_state_changed.is_connected(_on_gear_state_changed):
			_plane.gear_state_changed.disconnect(_on_gear_state_changed)

	_plane = plane
	visible = is_instance_valid(_plane)

	if is_instance_valid(_plane):
		if _plane.has_signal("telemetry_updated"):
			_plane.telemetry_updated.connect(_on_telemetry_updated)
		if _plane.has_signal("camera_mode_changed"):
			_plane.camera_mode_changed.connect(_on_camera_mode_changed)
		if _plane.has_signal("gear_state_changed"):
			_plane.gear_state_changed.connect(_on_gear_state_changed)
		_update_camera_button_label(bool(_plane.get("is_first_person")))
		var plane_stats: Variant = _plane.get("stats")
		var has_retract: bool = bool(plane_stats.get("has_retractable_gear")) if plane_stats else false
		if _gear_btn:
			_gear_btn.visible = has_retract
			if has_retract:
				_update_gear_button(bool(_plane.get("gear_deployed")), float(_plane.get("current_gear")))
	elif _gear_btn:
		_gear_btn.visible = false

func _on_camera_mode_changed(is_first_person: bool) -> void:
	_update_camera_button_label(is_first_person)

func _on_gear_state_changed(deployed: bool, progress: float) -> void:
	_update_gear_button(deployed, progress)

func _on_telemetry_updated(
	speed: float,
	cruise_spd: float,
	alt_msl: float,
	alt_agl: float,
	vs: float,
	thr: float,
	flp: float,
	fuel: float,
	refueling: bool,
	pitch: float,
	roll: float,
	is_braking: bool,
	is_stalling: bool
) -> void:
	if instruments:
		instruments.update_data(speed, cruise_spd, alt_msl, alt_agl, vs, thr, flp, fuel, refueling, pitch, roll, is_braking, is_stalling)
