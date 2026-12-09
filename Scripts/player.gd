extends CharacterBody3D

@onready var camera = $CameraPivot/Camera3D
@onready var theGreatSpeakerV2 = %TheGreatSpeakerV2
@onready var cameraPivot = $CameraPivot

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

var boost = 0
var rampCooldown = 0
var horizontalVelocity = Vector3.ZERO

var impactTriggered = false

@onready var impactFrame = $CanvasLayer/ImpactFrame


func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.1


func _input(event):
	# TEST HOTKEY: press I to fire the impact frame (remove when you're done tuning)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		impactFrame.play(camera, Vector2(0.5, 0.5))
	
	if event is InputEventMouseMotion:
		rotate_y(event.relative.x * -0.003)
		camera.rotate_x(event.relative.y * -0.003)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-90), deg_to_rad(90))

func _process(delta):
	maximumSpeed = normalSpeed * 2 + normalSpeed/2
	boostAmount = normalSpeed * 2
	slowAmount = normalSpeed/10
	
	var wallSliding = false

	if is_on_wall() and velocity.y < 0:
		wallSliding = true
	else:
		wallSliding = false
	
	if is_on_wall():
		if !wallSliding:
			return
		
		var wallNormal = get_wall_normal()
		var tiltDirection = wallNormal.dot(cameraPivot.global_basis.x)
		var targetTilt = -tiltDirection * deg_to_rad(15)
		
		if Input.is_action_just_pressed("jump"):
			if is_on_wall():
				velocity.y = 12.0
				velocity.x += wallNormal.x * 8.0
				velocity.z += wallNormal.z * 8.0
			else:
				velocity.y = 4.5
			
		
		cameraPivot.rotation.z = lerp_angle(cameraPivot.rotation.z, targetTilt, 10.0 * delta)
	else:
		cameraPivot.rotation.z = lerp_angle(cameraPivot.rotation.z, 0.0, 10.0 * delta)
		
	
	if !impactTriggered:
		normalSpeed += 1
	
	if normalSpeed > 200 and !impactTriggered:
		
		impactTriggered = true
		theGreatSpeakerV2.stream = preload("res://Audio/SFX/impactSound.mp3")
		theGreatSpeakerV2.play()
		await get_tree().create_timer(8).timeout
		impactFrame.play(camera, Vector2(0.5, 0.5))
		
		await impactFrame.finished
		
		normalSpeed = 15
	



func _physics_process(delta):
	rampCooldown = max(rampCooldown - delta, 0.0)
	floor_snap_length = 0.0 if rampCooldown > 0.0 else 0.1
	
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
	var floorNormal = Vector3.UP
	
	if wasOnFloor:
		floorNormal = get_floor_normal()
	
	var acceleration = groundAcceleration if wasOnFloor else airAcceleration
	horizontalVelocity = horizontalVelocity.move_toward(targetVelocity, acceleration * delta)
	
	if wasOnFloor and rampCooldown <= 0.0:
		velocity = horizontalVelocity.slide(floorNormal)
	else:
		velocity.x = horizontalVelocity.x
		velocity.z = horizontalVelocity.z
	
	if wasOnFloor and rampCooldown <= 0.0:
		var rampRelease = getRampRelease(floorNormal, horizontalVelocity)
	
		if rampRelease > 1.0:
			velocity.y = max(velocity.y, rampRelease)
			rampCooldown = rampReleaseCooldown
	
	if not wasOnFloor:
		var gravityStrength = gravity
	
		if velocity.y < 0.0:
			gravityStrength *= fallGravityMultiplier
	
		velocity.y -= gravityStrength * delta
	
	if Input.is_action_just_pressed("jump") and wasOnFloor:
		var slopeBonus = getSlopeLaunch(floorNormal, horizontalVelocity, maxJumpSlopeBonus)
		velocity.y = max(velocity.y, 0.0) + jumpVelocity + slopeBonus
		rampCooldown = rampReleaseCooldown
	
	var targetRoll = 0.0
	
	if horizontalInput > 0.0:
		targetRoll = deg_to_rad(-cameraTilt)
	elif horizontalInput < 0.0:
		targetRoll = deg_to_rad(cameraTilt)
	
	camera.rotation.z = lerp_angle(camera.rotation.z, targetRoll, delta * cameraTurnSpeed)
	
	move_and_slide()
	
	if is_on_wall():
		horizontalVelocity = Vector3(velocity.x, 0.0, velocity.z)


func getSlopeLaunch(floorNormal: Vector3, horizontalVelocity: Vector3, maximumBonus: float) -> float:
	var slopeAngle = rad_to_deg(floorNormal.angle_to(Vector3.UP))
	var slopeFactor = clamp((slopeAngle - minLaunchSlope) / (maxLaunchSlope - minLaunchSlope), 0.0, 1.0)
	var speed = horizontalVelocity.length()
	var speedFactor = clamp((speed - minLaunchSpeed) / (maxLaunchSpeed - minLaunchSpeed), 0.0, 1.0)
	var uphillDirection = Vector3.UP - floorNormal * floorNormal.dot(Vector3.UP)
	
	if uphillDirection.length() < 0.001:
		return 0.0
	
	uphillDirection = uphillDirection.normalized()
	var uphillAlignment = max(horizontalVelocity.normalized().dot(uphillDirection), 0.0)
	
	return maximumBonus * slopeFactor * speedFactor * uphillAlignment


func getRampRelease(floorNormal: Vector3, horizontalVelocity: Vector3) -> float:
	var slopeAngle = rad_to_deg(floorNormal.angle_to(Vector3.UP))
	
	if slopeAngle < rampReleaseAngle:
		return 0.0
	
	var speed = horizontalVelocity.length()
	
	if speed < rampReleaseSpeed:
		return 0.0
	
	var uphillDirection = Vector3.UP - floorNormal * floorNormal.dot(Vector3.UP)
	
	if uphillDirection.length() < 0.001:
		return 0.0
	
	uphillDirection = uphillDirection.normalized()
	var uphillAlignment = max(horizontalVelocity.normalized().dot(uphillDirection), 0.0)
	var slopeFactor = clamp((slopeAngle - rampReleaseAngle) / 35.0, 0.0, 1.0)
	var speedFactor = clamp((speed - rampReleaseSpeed) / 30.0, 0.0, 1.0)
	
	return speed * rampReleasePower * slopeFactor * speedFactor * uphillAlignment
