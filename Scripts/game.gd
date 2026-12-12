extends Node3D

const drone = preload("uid://bx0glpj7iooa0")
@onready var theGreatMusicPlayer = $World/TheGreatMusicPlayer


func _ready():
	theGreatMusicPlayer.stream = preload("res://Audio/Music/Convergence.mp3")
	theGreatMusicPlayer.play()
	spawnLoop()


func spawnLoop():
	while true:
		await get_tree().create_timer(randf_range(1.0, 10.0)).timeout
		spawnDrone()


func spawnDrone():
	var newDrone = drone.instantiate()
	
	get_tree().current_scene.add_child(newDrone)
	
	newDrone.formationSide = [-1.0, 1.0].pick_random()
	newDrone.startWarp()
