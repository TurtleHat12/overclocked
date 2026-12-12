extends Node3D

@onready var player = get_tree().current_scene.get_node("Player")
@onready var camera = player.get_node("CameraPivot/Camera3D")
@onready var right = $Right
@onready var left = $Left
@onready var core = $Core
@onready var barrels = $"Core/Barrel(s)"

@onready var audioStreamPlayer3d = $AudioStreamPlayer3D

var speedScale = 2.0
var stayAwayRadius = 10.0

var moveSmoothing = 3.0
var turnSmoothing = 6.0
var slowRadius = 3.0
var repositionDoneRadius = 2.0

var currentVelocity = Vector3.ZERO
var repositioning = false

var hasOpened = false
var centerRadius = 180.0

var formationSide = 1.0

var separationRadius = 5.0
var separationStrength = 4.0
var expandedSeparationStrength = 9.0

var crowdedTime = 0.0
var expansionDelay = 3.0
var expanded = false

var bankAngle = 0.0
var maxBank = 55.0
var bankPerTurn = 0.4
var bankSmoothing = 8.0

var warping = false
var warpPhase = 0
var warpTime = 0.0
var warpSide = 1.0

var warpStreakDuration = 0.55
var warpTurnDuration = 0.6
var warpStartAhead = 90.0
var warpMinFront = 8.0
var warpStartSide = 22.0
var warpStartHeight = 14.0
var warpDropDistance = 45.0
var warpDropSide = 12.0
var warpGlideDistance = 25.0
var warpGlideRadius = 6.0
var warpGlideSpeed = 12.0
var warpStretch = 14.0
var warpSqueeze = 0.5
var warpTrailLength = 40.0
var warpFlashSize = 5.0

var warpStartLocal = Vector3.ZERO
var warpDropLocal = Vector3.ZERO
var warpGlideLocal = Vector3.ZERO

var warpTrail: MeshInstance3D
var warpTrailMaterial: StandardMaterial3D

var lifeSpan = 15.0
var lifeTime = 0.0
var leaving = false
var leaveDirection = Vector3.ZERO
var leaveSpeed = 10.0
var leaveAcceleration = 40.0
var leaveTime = 0.0
var leaveDuration = 4.0

var firing = false
var fireRate = 4
var death = false


func _ready():
	process_physics_priority = 1
	add_to_group("drones")
	createWarpTrail()


func _exit_tree():
	if is_instance_valid(warpTrail):
		warpTrail.queue_free()


func getCameraTarget():
	var camera_forward = -camera.global_transform.basis.z
	var camera_right = camera.global_transform.basis.x
	var camera_up = camera.global_transform.basis.y
	
	return (camera.global_position + camera_forward * 12.0 + camera_right * formationSide * 3.0 + camera_up * 1.0)


func getSeparationOffset():
	var separation = Vector3.ZERO
	var cameraRight = camera.global_transform.basis.x
	var cameraUp = camera.global_transform.basis.y
	
	var radius = separationRadius
	if expanded:
		radius *= 1.7
	
	for other in get_tree().get_nodes_in_group("drones"):
		if other == self or other.warping or other.leaving:
			continue
		
		var difference = global_position - other.global_position
		
		var horizontal = difference.dot(cameraRight)
		var vertical = difference.dot(cameraUp)
		
		var screenDifference = cameraRight * horizontal + cameraUp * vertical
		var distance = screenDifference.length()
		
		if distance > 0.01 and distance < radius:
			var strength = 1.0 - distance / radius
			separation += screenDifference.normalized() * strength
	
	if separation.length() > 0.01:
		var strength = separationStrength
		if expanded:
			strength = expandedSeparationStrength
		
		separation = separation.normalized() * strength
	
	return separation


func smoothLookAt(target, delta):
	var direction = target - global_position
	
	if direction.length() < 0.01:
		return
	
	var targetBasis = Basis.looking_at(direction.normalized(), Vector3.UP)
	var targetRotation = (targetBasis * Basis(Vector3(0, 0, 1), bankAngle)).get_rotation_quaternion()
	
	var currentRotation = global_basis.get_rotation_quaternion()
	var weight = 1.0 - exp(-turnSmoothing * delta)
	var oldForward = -global_basis.z.normalized()
	
	global_basis = Basis(currentRotation.slerp(targetRotation, weight))
	
	var newForward = -global_basis.z.normalized()
	var turnRate = oldForward.cross(newForward).y / delta
	var bankLimit = deg_to_rad(maxBank)
	var targetBank = clamp(turnRate * bankPerTurn, -bankLimit, bankLimit)
	
	bankAngle = lerp(bankAngle, targetBank, 1.0 - exp(-bankSmoothing * delta))


func smoothMoveTo(destination, speed, delta):
	var toDestination = destination - global_position
	var distanceLeft = toDestination.length()
	
	var desiredVelocity = Vector3.ZERO
	
	if distanceLeft > 0.05:
		var arriveScale = clamp(distanceLeft / slowRadius, 0.0, 1.0)
		desiredVelocity = toDestination.normalized() * speed * arriveScale
	
	var weight = 1.0 - exp(-moveSmoothing * delta)
	
	currentVelocity = currentVelocity.lerp(desiredVelocity, weight)
	global_position += currentVelocity * delta


func isInFront():
	var localPosition = camera.global_transform.affine_inverse() * global_position
	return localPosition.z < 0.0


func keepInFront(minDistance):
	var localPosition = camera.global_transform.affine_inverse() * global_position
	
	if localPosition.z > -minDistance:
		localPosition.z = -minDistance
		global_position = camera.global_transform * localPosition


func setOpened(open):
	if open:
		left.position.x = 0
		right.position.x = 0
		core.scale = Vector3(1, 1, 1)
		core.visible = true
	else:
		left.position.x = -0.5
		right.position.x = 0.5
		core.scale = Vector3(1, 1, 0.2)
		core.visible = false


func getWarpPosition(localPosition):
	return camera.global_position + camera.global_basis * localPosition


func applyStretch(amount):
	var squeeze = 1.0 - warpSqueeze * amount
	var length = 1.0 + warpStretch * amount
	var newBasis = Basis(global_basis.get_rotation_quaternion())
	
	global_basis = newBasis.scaled_local(Vector3(squeeze, squeeze, length))


func createWarpTrail():
	warpTrail = MeshInstance3D.new()
	
	var cylinder = CylinderMesh.new()
	cylinder.top_radius = 0.08
	cylinder.bottom_radius = 0.08
	cylinder.height = 1.0
	
	warpTrail.mesh = cylinder
	
	warpTrailMaterial = StandardMaterial3D.new()
	warpTrailMaterial.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warpTrailMaterial.albedo_color = Color(0.15, 0.5, 1.0, 0.8)
	warpTrailMaterial.emission_enabled = true
	warpTrailMaterial.emission = Color(0.1, 0.4, 1.0)
	warpTrailMaterial.emission_energy_multiplier = 4.0
	warpTrailMaterial.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	
	warpTrail.material_override = warpTrailMaterial
	warpTrail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	get_tree().current_scene.add_child(warpTrail)
	warpTrail.visible = false


func updateWarpTrail(tailPosition, headPosition, alpha):
	var direction = headPosition - tailPosition
	var distance = direction.length()
	
	if distance < 0.01:
		return
	
	warpTrail.visible = true
	warpTrail.global_position = (tailPosition + headPosition) / 2.0
	warpTrail.look_at(headPosition, Vector3.UP)
	warpTrail.scale = Vector3(1, distance, 1)
	warpTrailMaterial.albedo_color.a = alpha * 0.8


func spawnFlash(flashPosition, flashSize):
	var flash = MeshInstance3D.new()
	var flashMesh = SphereMesh.new()
	
	flashMesh.radius = 1.0
	flashMesh.height = 2.0
	flash.mesh = flashMesh
	
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.3, 0.65, 1.0, 1.0)
	material.emission_enabled = true
	material.emission = Color(0.2, 0.5, 1.0)
	material.emission_energy_multiplier = 6.0
	
	flash.material_override = material
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	get_tree().current_scene.add_child(flash)
	flash.global_position = flashPosition
	flash.scale = Vector3.ONE * 0.1
	
	var tween = flash.create_tween()
	tween.set_parallel(true)
	
	tween.tween_property(flash, "scale", Vector3.ONE * flashSize, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(flash.queue_free)


func startWarp():
	warpSide = 1.0 if randf() < 0.5 else -1.0
	
	var height = randf_range(-warpStartHeight, warpStartHeight)
	var angle = randf() * TAU
	var radius = sqrt(randf()) * warpGlideRadius
	
	warpStartLocal = Vector3(warpSide * warpStartSide, height, -warpStartAhead)
	warpDropLocal = Vector3(warpSide * warpDropSide, height * 0.5, -warpDropDistance)
	warpGlideLocal = Vector3(cos(angle) * radius, sin(angle) * radius, -warpGlideDistance)
	
	warpPhase = 0
	warpTime = 0.0
	warping = true
	hasOpened = false
	currentVelocity = Vector3.ZERO
	
	global_position = getWarpPosition(warpStartLocal)
	setOpened(false)
	applyStretch(1.0)
	warpTrail.visible = false


func updateWarp(delta):
	var oldPosition = global_position
	var target = player.global_position + Vector3(0, 1.5, 0)
	
	warpTime += delta
	
	if warpPhase == 0:
		var progress = clamp(warpTime / warpStreakDuration, 0.0, 1.0)
		var remaining = 1.0 - progress
		var eased = 1.0 - pow(remaining, 4.0)
		
		var startWorld = getWarpPosition(warpStartLocal)
		var dropWorld = getWarpPosition(warpDropLocal)
		var direction = (dropWorld - startWorld).normalized()
		
		global_position = startWorld.lerp(dropWorld, eased)
		global_basis = Basis.looking_at(direction, Vector3.UP)
		applyStretch(remaining * remaining)
		
		var tail = global_position - direction * warpTrailLength * remaining
		updateWarpTrail(tail, global_position, remaining)
		
		currentVelocity = (global_position - oldPosition) / delta
		
		if progress >= 1.0:
			warpPhase = 1
			warpTime = 0.0
			warpTrail.visible = false
			currentVelocity = Vector3.ZERO
			bankAngle = warpSide * deg_to_rad(maxBank)
			applyStretch(0.0)
			spawnFlash(global_position, warpFlashSize)
		
		keepInFront(warpMinFront)
	
	elif warpPhase == 1:
		global_position = getWarpPosition(warpDropLocal)
		keepInFront(warpMinFront)
		smoothLookAt(target, delta)
		
		if warpTime >= warpTurnDuration * 0.5:
			hasOpened = true
			setOpened(true)
			audioStreamPlayer3d.stream = preload("res://Audio/SFX/droneArrive.mp3")
			audioStreamPlayer3d.play()
		
		if warpTime >= warpTurnDuration:
			warpPhase = 2
			warpTime = 0.0
	
	else:
		global_position += player.velocity * delta
		smoothLookAt(target, delta)
		smoothMoveTo(getWarpPosition(warpGlideLocal), warpGlideSpeed, delta)
		keepInFront(warpMinFront)
		
		if global_position.distance_to(getWarpPosition(warpGlideLocal)) < repositionDoneRadius or warpTime > 3.0:
			warping = false
			repositioning = false

var leaveHeading = Vector3.ZERO
var leaveTurnSmoothing = 2.5
var leaveBankAngle = 75
var leaveBankSmoothing = 4
var leaveBank = 0

func startLeaving():
	leaving = true
	firing = false
	repositioning = false
	leaveSpeed = 10.0
	leaveTime = 0.0
	
	
	var cameraRight = camera.global_transform.basis.x
	cameraRight.y = 0.0
	cameraRight = cameraRight.normalized()
	
	var localPosition = camera.global_transform.affine_inverse() * global_position
	var side = 1.0 if localPosition.x >= 0.0 else -1.0
	
	leaveDirection = (cameraRight * side + Vector3(0, 0.1, 0)).normalized()
	leaveHeading = -global_basis.z.normalized()
	leaveBank = -side * deg_to_rad(leaveBankAngle)


func updateLeaving(delta):
	leaveTime += delta
	leaveSpeed += leaveAcceleration * delta
	
	global_position += player.velocity * delta
	var frontBefore = isInFront()
	
	leaveHeading = leaveHeading.slerp(leaveDirection, 1.0 - exp(-leaveTurnSmoothing * delta)).normalized()
	
	smoothLookAt(global_position + leaveHeading, delta)
	bankAngle = lerp(bankAngle, leaveBank, 1.0 - exp(-leaveBankSmoothing * delta))
	global_position += leaveHeading * leaveSpeed * delta
	
	if frontBefore:
		keepInFront(warpMinFront)
	
	var tail = global_position - leaveHeading * warpTrailLength * 0.5
	updateWarpTrail(tail, global_position, clamp(leaveTime / 1.0, 0.0, 1.0) * 0.6)
	
	if leaveTime >= leaveDuration:
		queue_free()


var bulletScene = preload("res://Scenes/bullet.tscn")
var fireTimer = 0.0

func startFiring():
	if leaving:
		return
	
	firing = true

func shoot():
	var barrelList = barrels.get_children()
	var barrel = barrelList.pick_random()
	var instance = bulletScene.instantiate()
	
	instance.position = barrel.global_position
	get_tree().current_scene.add_child(instance)

func die():
	self.queue_free()

func _process(delta):
	if death:
		die()
	
	var distanceToPlayer = player.global_position.distance_to(self.global_position)
	
	if distanceToPlayer <= 12:
		startFiring()

func _physics_process(delta):
	if warping:
		updateWarp(delta)
		return
	
	if leaving:
		updateLeaving(delta)
		return
	
	lifeTime += delta
	
	if lifeTime >= lifeSpan:
		startLeaving()
		return
	
	global_position += player.velocity * delta
	var frontBefore = isInFront()
	
	var isVisible = camera.is_position_in_frustum(global_position)
	var playerSpeed = Vector2(player.velocity.x, player.velocity.z).length()
	
	var distance = global_position.distance_to(player.global_position)
	
	var baseSpeed = 2.0 + playerSpeed
	var speed = baseSpeed + distance * speedScale
	
	var target = player.global_position + Vector3(0, 1.5, 0)
	
	var separation = getSeparationOffset()
	
	if not isVisible:
		repositioning = true
	
	if repositioning:
		var cameraTarget = getCameraTarget() + separation
		
		if isVisible:
			smoothLookAt(target, delta)
		else:
			smoothLookAt(cameraTarget, delta)
		
		smoothMoveTo(cameraTarget, speed, delta)
		
		if isVisible and global_position.distance_to(cameraTarget) < repositionDoneRadius:
			repositioning = false
	
	else:
		smoothLookAt(target, delta)
		
		var direction = (target - global_position).normalized()
		var stoppingPoint = target - direction * stayAwayRadius
		
		var finalTarget = stoppingPoint + separation
		
		if isVisible and separation.length() > 0.5:
			if global_position.distance_to(finalTarget) > repositionDoneRadius:
				crowdedTime += delta
			else:
				crowdedTime = 0.0
		else:
			crowdedTime = 0.0
		
		if crowdedTime >= expansionDelay:
			expanded = true
		
		smoothMoveTo(finalTarget, speed, delta)
		
		var isAtStoppingPoint = global_position.distance_to(finalTarget) < repositionDoneRadius
		
		if isAtStoppingPoint:
			startFiring()
		else:
			firing = false
		
		if expanded and separation.length() < 0.5:
			expanded = false
			crowdedTime = 0.0
	
	if frontBefore:
		keepInFront(warpMinFront)
	
	if firing:
		fireTimer -= delta
		
		if fireTimer <= 0.0:
			fireTimer = 1.0 / fireRate
			shoot()
	
	var screenPosition = camera.unproject_position(global_position)
	var viewportSize = get_viewport().get_visible_rect().size
	var screenCenter = viewportSize / 2.0
	
	var distanceFromCenter = screenPosition.distance_to(screenCenter)
	
	if isVisible and distanceFromCenter < centerRadius:
		hasOpened = true
	
	if not isVisible:
		hasOpened = false
	
	setOpened(hasOpened)
