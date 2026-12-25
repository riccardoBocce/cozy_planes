extends Area3D

@export var station_name: String = "Stazione Carburante"

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node3D) -> void:
	if "is_refueling" in body:
		body.is_refueling = true

func _on_body_exited(body: Node3D) -> void:
	if "is_refueling" in body:
		body.is_refueling = false
