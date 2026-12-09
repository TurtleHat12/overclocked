
extends RigidBody3D

@onready var player = get_tree().current_scene.get_node_or_null("Player")
@onready var detectionArea = $detectionArea
@onready var audioStreamPlayer3d = $AudioStreamPlayer3D
@onready var collisionShape3d = $CollisionShape3D

var broken = false
var impactMultiplier = 1.5
var minimumSpeed = -1

var doorSounds = [preload("res://Audio/SFX/door.mp3")]

func _ready():
	freeze = true
	detectionArea.body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if broken or body != player:
		return
	
	var playerSpeed = Vector3(body.velocity.x, 0, body.velocity.z).length()
	
	if playerSpeed < minimumSpeed:
		return
	
	broken = true
	freeze = false
	collisionShape3d.set_deferred("disabled", true)
	
	var impactDirection = (global_position - body.global_position).normalized()
	
	audioStreamPlayer3d.stream = doorSounds.pick_random()
	audioStreamPlayer3d.play()
	
	apply_central_impulse((impactDirection + Vector3.UP * 0.5).normalized() * playerSpeed * impactMultiplier)
	apply_torque_impulse(Vector3(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0), randf_range(-5.0, 5.0)))
