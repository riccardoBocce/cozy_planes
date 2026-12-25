class_name ThrustModels
extends RefCounted

# Modelli di propulsione separati richiamabili da PlaneData.
# Ogni aereo seleziona il proprio modello senza condizioni ad-hoc in plane.gd.

enum Type {
	NONE,                 # Aliante puro / nessuna spinta
	PROPELLER,            # Motore ad elica (calo lineare della spinta con la velocità)
	TURBOFAN,             # Turbofan subsonico (spinta quasi costante con la velocità)
	TURBOFAN_AFTERBURNER  # Turbofan da caccia con postbruciatore (es. F-15)
}

static func has_propulsion(model: Type) -> bool:
	return model != Type.NONE

static func get_afterburner_ratio(model: Type, throttle: float, stats: Resource) -> float:
	if model != Type.TURBOFAN_AFTERBURNER:
		return 0.0
	var thresh: float = clamp(stats.afterburner_threshold, 0.5, 0.98)
	if throttle <= thresh:
		return 0.0
	return clamp((throttle - thresh) / (1.0 - thresh), 0.0, 1.0)

static func compute_thrust(model: Type, throttle: float, forward_speed: float, stats: Resource) -> float:
	var t: float = clamp(throttle, 0.0, 1.0)
	match model:
		Type.NONE:
			return 0.0
		Type.PROPELLER:
			var zero_speed: float = max(1.0, stats.cruise_speed * max(1.1, stats.prop_max_speed_ratio))
			var speed_factor: float = clamp(1.0 - (forward_speed / zero_speed), 0.0, 1.0)
			return t * stats.max_thrust * speed_factor
		Type.TURBOFAN:
			var speed_ratio: float = forward_speed / max(1.0, stats.cruise_speed)
			var ram_factor: float = clamp(1.0 - 0.10 * min(speed_ratio, 1.0) + 0.08 * max(0.0, speed_ratio - 1.0), 0.80, 1.15)
			return t * stats.max_thrust * ram_factor
		Type.TURBOFAN_AFTERBURNER:
			var thresh: float = clamp(stats.afterburner_threshold, 0.5, 0.98)
			var dry_ratio: float = clamp(t / thresh, 0.0, 1.0)
			var ab_ratio: float = get_afterburner_ratio(model, t, stats)
			var speed_ratio: float = forward_speed / max(1.0, stats.cruise_speed)
			var ram_boost: float = 1.0 + 0.14 * clamp(speed_ratio - 0.5, 0.0, 1.5)
			var ab_mult: float = lerp(1.0, max(1.0, stats.afterburner_multiplier), ab_ratio)
			return dry_ratio * stats.max_thrust * ab_mult * ram_boost
	return 0.0

static func compute_fuel_consumption(model: Type, throttle: float, stats: Resource) -> float:
	var t: float = clamp(throttle, 0.0, 1.0)
	match model:
		Type.NONE:
			return 0.0
		Type.TURBOFAN_AFTERBURNER:
			var thresh: float = clamp(stats.afterburner_threshold, 0.5, 0.98)
			var dry_ratio: float = clamp(t / thresh, 0.0, 1.0)
			var base_burn: float = lerp(stats.fuel_consumption_idle, stats.fuel_consumption_max, dry_ratio * dry_ratio)
			var ab_ratio: float = get_afterburner_ratio(model, t, stats)
			return base_burn * lerp(1.0, max(1.0, stats.afterburner_fuel_mult), ab_ratio)
		_:
			return lerp(stats.fuel_consumption_idle, stats.fuel_consumption_max, t * t)
