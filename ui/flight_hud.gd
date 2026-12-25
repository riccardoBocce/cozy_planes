class_name FlightHUD
extends CanvasLayer

@onready var instruments: FlightInstruments = $FlightInstruments

var _plane: Node = null

func set_plane(plane: Node) -> void:
	if is_instance_valid(_plane) and _plane.has_signal("telemetry_updated"):
		if _plane.telemetry_updated.is_connected(_on_telemetry_updated):
			_plane.telemetry_updated.disconnect(_on_telemetry_updated)

	_plane = plane
	visible = is_instance_valid(_plane)

	if is_instance_valid(_plane) and _plane.has_signal("telemetry_updated"):
		_plane.telemetry_updated.connect(_on_telemetry_updated)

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
