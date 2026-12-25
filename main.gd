extends Node3D

@export var default_map: MapData
@export var default_plane: PlaneData
@export var plane_scene: PackedScene = preload("res://aircraft/plane.tscn")

@onready var flight_hud: FlightHUD = get_node_or_null("FlightHUD")

var current_map: Node3D = null
var current_plane: CharacterBody3D = null

func _ready() -> void:
	if default_map:
		load_session(default_map, default_plane)

func load_session(map_data: MapData, plane_data: PlaneData = null) -> void:
	if not map_data or not map_data.map_scene:
		push_error("Main: map_data o map_scene mancante.")
		return

	_clear_session()

	# 1. Istanzia la mappa scelta
	var map_inst := map_data.map_scene.instantiate()
	if not (map_inst is Node3D):
		push_error("Main: la scena della mappa non estende Node3D.")
		map_inst.queue_free()
		return
	current_map = map_inst
	add_child(current_map)

	# 2. Cerca il punto di spawn (Marker3D chiamato "SpawnPoint") nella mappa
	var spawn_xform := Transform3D.IDENTITY
	var spawn_point := current_map.find_child("SpawnPoint", true, false) as Node3D
	if spawn_point:
		spawn_xform = spawn_point.global_transform
	else:
		push_warning("Main: nessun nodo 'SpawnPoint' trovato nella mappa '%s'." % map_data.map_name)

	# 3. Istanzia l'aereo con il PlaneData scelto e posizionalo sullo SpawnPoint prima di _ready()
	if not plane_scene:
		push_error("Main: plane_scene non assegnata.")
		return
	var plane_inst := plane_scene.instantiate() as CharacterBody3D
	if not plane_inst:
		push_error("Main: plane_scene non istanzia un CharacterBody3D.")
		return

	if plane_data and "stats" in plane_inst:
		plane_inst.stats = plane_data
	plane_inst.transform = spawn_xform
	current_plane = plane_inst
	add_child(current_plane)

	# 4. Collega automaticamente ogni Terrain3D della mappa e l'HUD all'aereo attivo
	_bind_terrain_collision_targets(current_map, current_plane)
	if flight_hud:
		flight_hud.set_plane(current_plane)

func _clear_session() -> void:
	if flight_hud:
		flight_hud.set_plane(null)
	if current_plane:
		remove_child(current_plane)
		current_plane.queue_free()
		current_plane = null
	if current_map:
		remove_child(current_map)
		current_map.queue_free()
		current_map = null

func _bind_terrain_collision_targets(root: Node, target: Node3D) -> void:
	for node in root.find_children("*", "Terrain3D", true, false):
		node.set("collision_target", target)
