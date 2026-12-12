extends Node3D

@onready var player = get_tree().current_scene.get_node_or_null("Player")

var speed = 50
var direction = Vector3.ZERO
var startPos = Vector3.ZERO
var lifeTime = 0.0
var lifeSpan = 6.0

func _ready():
	if player == null:
		print("PLAYER NOT FOUND")
		queue_free()
		return
	
	direction = global_position.direction_to(player.global_position)

func _physics_process(delta):
	global_position += direction * speed * delta
	
	lifeTime += delta
	
	if lifeTime >= lifeSpan:
		queue_free()
