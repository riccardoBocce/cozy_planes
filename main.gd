extends Node3D

@export var default_map: MapData
@export var default_plane: PlaneData
@export var plane_scene: PackedScene = preload("res://aircraft/plane.tscn")

@onready var flight_hud: FlightHUD = get_node_or_null("FlightHUD")
@onready var pause_menu: Node = get_node_or_null("PauseMenu")

var current_map: Node3D = null
var current_plane: CharacterBody3D = null
var current_map_data: MapData = null
var current_plane_data: PlaneData = null

func _ready() -> void:
	if pause_menu:
		pause_menu.respawn_requested.connect(respawn_plane)
		pause_menu.session_change_requested.connect(load_session)
	if default_map:
		load_session(default_map, default_plane)

func load_session(map_data: MapData, plane_data: PlaneData = null) -> void:
	if not map_data or not map_data.map_scene:
		push_error("Main: map_data o map_scene mancante.")
		return

	# Se la mappa è già caricata, sostituisci solo l'aereo (cambio velivolo istantaneo)
	if current_map and current_map_data == map_data:
		current_plane_data = plane_data
		respawn_plane()
		return

	_clear_session()
	current_map_data = map_data
	current_plane_data = plane_data

	# 1. Istanzia la mappa scelta
	var map_inst := map_data.map_scene.instantiate()
	if not (map_inst is Node3D):
		push_error("Main: la scena della mappa non estende Node3D.")
		map_inst.queue_free()
		return
	current_map = map_inst
	add_child(current_map)

	# 2. Spawna l'aereo sullo SpawnPoint e collega Terrain3D / HUD / PauseMenu
	_spawn_plane()

func respawn_plane() -> void:
	if not current_map:
		if current_map_data:
			load_session(current_map_data, current_plane_data)
		return
	_clear_plane()
	_spawn_plane()

func _spawn_plane() -> void:
	var spawn_xform := Transform3D.IDENTITY
	var spawn_point := current_map.find_child("SpawnPoint", true, false) as Node3D
	if spawn_point:
		spawn_xform = spawn_point.global_transform
	else:
		push_warning("Main: nessun nodo 'SpawnPoint' trovato nella mappa '%s'." % (current_map_data.map_name if current_map_data else ""))

	if not plane_scene:
		push_error("Main: plane_scene non assegnata.")
		return
	var plane_inst := plane_scene.instantiate() as CharacterBody3D
	if not plane_inst:
		push_error("Main: plane_scene non istanzia un CharacterBody3D.")
		return

	if current_plane_data and "stats" in plane_inst:
		plane_inst.stats = current_plane_data
	plane_inst.transform = spawn_xform
	current_plane = plane_inst
	add_child(current_plane)

	_bind_terrain_collision_targets(current_map, current_plane)
	if flight_hud:
		flight_hud.set_plane(current_plane)
	if pause_menu and pause_menu.has_method("set_active_session"):
		pause_menu.set_active_session(current_map_data, current_plane_data)

func _clear_plane() -> void:
	if flight_hud:
		flight_hud.set_plane(null)
	if current_plane:
		remove_child(current_plane)
		current_plane.queue_free()
		current_plane = null

func _clear_session() -> void:
	_clear_plane()
	if current_map:
		remove_child(current_map)
		current_map.queue_free()
		current_map = null
	current_map_data = null
	current_plane_data = null

func _bind_terrain_collision_targets(root: Node, target: Node3D) -> void:
	for node in root.find_children("*", "Terrain3D", true, false):
		node.set("collision_target", target)
