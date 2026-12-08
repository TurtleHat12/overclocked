
extends Node3D

@onready var player = get_tree().current_scene.get_node("Player")
@onready var camera = player.get_node("CameraPivot/Camera3D")

const drone = preload("uid://bx0glpj7iooa0")


func _ready():
	spawn_loop()


func spawn_loop():
	while true:
		await get_tree().create_timer(randf_range(1.0, 10.0)).timeout
		spawn_drone()


func spawn_drone():
	var newDrone = drone.instantiate()
	var side = [-1.0, 1.0].pick_random()
	var viewportSize = get_viewport().get_visible_rect().size
	var screenX = 0.0
	
	if side < 0:
		screenX = randf_range(0.06, 0.14)
	else:
		screenX = randf_range(0.86, 0.94)
	
	var screenY = randf_range(0.25, 0.75)
	var spawnPoint = Vector2(viewportSize.x * screenX, viewportSize.y * screenY)
	
	var rayDirection = camera.project_ray_normal(spawnPoint)
	
	get_tree().current_scene.add_child(newDrone)
	
	newDrone.formationSide = side
	newDrone.startWarp(rayDirection)
