extends CharacterBody3D

@onready var camera = $CameraPivot/Camera3D
@onready var theGreatSpeakerV2 = %TheGreatSpeakerV2
@onready var cameraPivot = $CameraPivot
@onready var theGreatMusicPlayer = %TheGreatMusicPlayer
@onready var hitTargetUI = $"hit Target/Control"


var normalSpeed = 5
var maximumSpeed
var boostAmount
var slowAmount

const groundAcceleration = 90
const airAcceleration = 90

const jumpVelocity = 12
const gravity = 35
const fallGravityMultiplier = 1.4

const minLaunchSlope = 8
const maxLaunchSlope = 45
const minLaunchSpeed = 15
const maxLaunchSpeed = 45
const maxJumpSlopeBonus = 25

const rampReleaseAngle = 25
const rampReleaseSpeed = 20
const rampReleasePower = 0.35
const rampReleaseCooldown = 0.35

const cameraTurnSpeed = 5
const cameraTilt = 6

const maxPitch = 89

const wallJumpUp = 12
const wallJumpPush = 8

var boost = 0
var rampCooldown = 0
var horizontalVelocity = Vector3.ZERO

var impactTriggered = false
var pitch = 0

@onready var impactFrame = $CanvasLayer/ImpactFrame


func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	floor_max_angle = deg_to_rad(55)
	floor_snap_length = 0.1


func _input(event):
	# TEST HOTKEY: press I to fire the impact frame (remove when you're done tuning)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		impactFrame.play(camera, Vector2(0.5, 0.5))
	
	if event is InputEventMouseMotion:
		var turnMuliplyer = 0.003
		var distanceLeft = deg_to_rad(90) - abs(rotation.y)
		var turningTowardsLimit = sign(rotation.y) == sign(-event.relative.x)
		
		if turningTowardsLimit and distanceLeft < deg_to_rad(45):
			turnMuliplyer *= distanceLeft / deg_to_rad(45)
		
		rotation.y = clamp(rotation.y - event.relative.x * turnMuliplyer, deg_to_rad(-90), deg_to_rad(90))
		pitch = clamp(pitch - event.relative.y * 0.003, deg_to_rad(-maxPitch), deg_to_rad(maxPitch))
		camera.rotation.x = pitch

func _process(delta):
	maximumSpeed = normalSpeed * 2 + normalSpeed / 2
	boostAmount = normalSpeed * 2
	slowAmount = normalSpeed / 10
	
	var wallSliding = is_on_wall_only() and velocity.y < 0
	
	if wallSliding:
		var wallNormal = get_wall_normal()
		var tiltDirection = wallNormal.dot(cameraPivot.global_basis.x)
		var targetTilt = -tiltDirection * deg_to_rad(15)
		
		cameraPivot.rotation.z = lerp_angle(cameraPivot.rotation.z, targetTilt, 10 * delta)
	else:
		cameraPivot.rotation.z = lerp_angle(cameraPivot.rotation.z, 0, 10 * delta)
	
	const endBitThing = 201
	
	if !impactTriggered:
		var t = theGreatMusicPlayer.get_playback_position() + AudioServer.get_time_since_last_mix()
		normalSpeed = lerp(5, 200, clamp(t / endBitThing, 0, 1))
		
		if t >= endBitThing:
			triggerImpact()
	
	var target = canISeeIt()
	
	if target != null and !camera.is_position_behind(target.global_position):
		hitTargetUI.position = camera.unproject_position(target.global_position) - hitTargetUI.size / 2
		hitTargetUI.visible = true
	else:
		hitTargetUI.visible = false
	
	if target != null and Input.is_action_just_pressed("attack"):
		target.death = true


func triggerImpact():
	impactTriggered = true
	theGreatSpeakerV2.stream = preload("res://Audio/SFX/impactSound.mp3")
	theGreatSpeakerV2.play()
	await get_tree().create_timer(8).timeout
	impactFrame.play(camera, Vector2(0.5, 0.5))
	
	await impactFrame.finished
	
	changeOfScene()
	
	normalSpeed = 15


func canISeeIt():
	var bestTarget = null
	var bestScore = -1
	var attackRange = 12
	
	for drone in get_tree().get_nodes_in_group("drones"):
		if !is_instance_valid(drone):
			continue
		
		var distance = camera.global_position.distance_to(drone.global_position)
		
		if distance > attackRange:
			continue
		
		var direction = (drone.global_position - camera.global_position).normalized()
		var cameraDirection = -camera.global_transform.basis.z
		var score = cameraDirection.dot(direction)
		
		if score > 0.75 and score > bestScore:
			bestScore = score
			bestTarget = drone
	
	return bestTarget



func _physics_process(delta):
	rampCooldown = max(rampCooldown - delta, 0)
	floor_snap_length = 0 if rampCooldown > 0.0 else 0.1
	
	boost = boostAmount if Input.is_action_pressed("shift") else 0.0
	
	var currentSpeed = normalSpeed
	
	if Input.is_action_pressed("forward"):
		currentSpeed = maximumSpeed
	
	currentSpeed += boost
	
	if Input.is_action_pressed("back"):
		currentSpeed -= slowAmount
	
	currentSpeed = max(currentSpeed, 0.0)
	
	var forward = transform.basis * Vector3(0, 0, -1)
	var right = transform.basis * Vector3(1, 0, 0)
	var horizontalInput = Input.get_axis("left", "right")
	var direction = (forward + right * horizontalInput).normalized()
	var targetVelocity = direction * currentSpeed
	
	var wasOnFloor = is_on_floor()
	var onWall = is_on_wall_only() and velocity.y < 0
	var wallNormal = get_wall_normal()
	var floorNormal = Vector3.UP
	
	if wasOnFloor:
		floorNormal = get_floor_normal()
	
	var acceleration = groundAcceleration if wasOnFloor else airAcceleration
	horizontalVelocity = horizontalVelocity.move_toward(targetVelocity, acceleration * delta)
	
	if wasOnFloor and rampCooldown <= 0:
		velocity = horizontalVelocity.slide(floorNormal)
	else:
		velocity.x = horizontalVelocity.x 
		velocity.z = horizontalVelocity.z
	
	if wasOnFloor and rampCooldown <= 0:
		var rampRelease = getRampRelease(floorNormal, horizontalVelocity)
	
		if rampRelease > 1:
			velocity.y = max(velocity.y, rampRelease)
			rampCooldown = rampReleaseCooldown
	
	if not wasOnFloor:
		var gravityStrength = gravity
	
		if velocity.y < 0:
			gravityStrength *= fallGravityMultiplier
	
		velocity.y -= gravityStrength * delta
	
	if Input.is_action_just_pressed("jump") and wasOnFloor:
		var slopeBonus = getSlopeLaunch(floorNormal, horizontalVelocity, maxJumpSlopeBonus)
		velocity.y = max(velocity.y, 0) + jumpVelocity + slopeBonus
		rampCooldown = rampReleaseCooldown
	elif Input.is_action_just_pressed("jump") and onWall:
		horizontalVelocity.x += wallNormal.x * wallJumpPush
		horizontalVelocity.z += wallNormal.z * wallJumpPush
		velocity.x = horizontalVelocity.x
		velocity.z = horizontalVelocity.z
		velocity.y = wallJumpUp
	
	var targetRoll = 0
	
	if horizontalInput > 0:
		targetRoll = deg_to_rad(-cameraTilt)
	elif horizontalInput < 0:
		targetRoll = deg_to_rad(cameraTilt)
	
	camera.rotation.z = lerp_angle(camera.rotation.z, targetRoll, delta * cameraTurnSpeed)
	
	move_and_slide()
	
	if is_on_wall():
		horizontalVelocity = Vector3(velocity.x, 0, velocity.z)


func getSlopeLaunch(floorNormal: Vector3, horizontalVelocity: Vector3, maximumBonus: float) -> float:
	var slopeAngle = rad_to_deg(floorNormal.angle_to(Vector3.UP))
	var slopeFactor = clamp((slopeAngle - minLaunchSlope) / (maxLaunchSlope - minLaunchSlope), 0, 1)
	var speed = horizontalVelocity.length()
	var speedFactor = clamp((speed - minLaunchSpeed) / (maxLaunchSpeed - minLaunchSpeed), 0, 1)
	var uphillDirection = Vector3.UP - floorNormal * floorNormal.dot(Vector3.UP)
	
	if uphillDirection.length() < 0.001:
		return 0
	
	uphillDirection = uphillDirection.normalized()
	var uphillAlignment = max(horizontalVelocity.normalized().dot(uphillDirection), 0.0)
	
	return maximumBonus * slopeFactor * speedFactor * uphillAlignment


func getRampRelease(floorNormal: Vector3, horizontalVelocity: Vector3) -> float:
	var slopeAngle = rad_to_deg(floorNormal.angle_to(Vector3.UP))
	
	if slopeAngle < rampReleaseAngle:
		return 0
	
	var speed = horizontalVelocity.length()
	
	if speed < rampReleaseSpeed:
		return 0
	
	var uphillDirection = Vector3.UP - floorNormal * floorNormal.dot(Vector3.UP)
	
	if uphillDirection.length() < 0.001:
		return 0
	
	uphillDirection = uphillDirection.normalized()
	var uphillAlignment = max(horizontalVelocity.normalized().dot(uphillDirection), 0)
	var slopeFactor = clamp((slopeAngle - rampReleaseAngle) / 35, 0, 1)
	var speedFactor = clamp((speed - rampReleaseSpeed) / 30, 0, 1)
	
	return speed * rampReleasePower * slopeFactor * speedFactor * uphillAlignment


func changeOfScene():
	pass
