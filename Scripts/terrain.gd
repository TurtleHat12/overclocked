
@tool
extends Node3D

@export_group("Player")
@export var playerPath: NodePath = NodePath("../Player")

@export_group("Terrain Settings")
@export var seed: int = 12345
@export var chunkSize: float = 128.0
@export_range(0.5, 10.0, 0.1) var cellSize: float = 2.0
@export var heightScale: float = 18.0
@export var detailScale: float = 3.0

@export_group("Terrain Growth")
@export var growthDistance: float = 2000.0
@export var growthSharpness: float = 1.0
@export_range(0.0, 1.0, 0.01) var minimumHeightMultiplier: float = 0.0

@export_group("Chunk Settings")
@export_range(1, 8, 1) var renderDistance: int = 3
@export_range(1, 10, 1) var unloadDistance: int = 4
@export_range(1, 16, 1) var chunksPerFrame: int = 1

const TERRAIN_NODE_NAME: String = "GeneratedChunks"

var player: Node3D
var terrainContainer: Node3D

var loadedChunks: Dictionary = {}
var pendingChunks: Array[Vector2i] = []

var noise: FastNoiseLite
var detailNoise: FastNoiseLite

var currentPlayerChunk: Vector2i = Vector2i.ZERO
var lastPlayerChunk: Vector2i = Vector2i(-999999, -999999)

var generationTimer: float = 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		return

	initializeTerrain()


func initializeTerrain() -> void:
	player = get_node_or_null(playerPath) as Node3D

	if player == null:
		push_error("TerrainGenerator: Could not find Player!")
		return

	# Main noise
	noise = FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.5

	# Detail noise
	detailNoise = FastNoiseLite.new()
	detailNoise.seed = seed + 1000
	detailNoise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detailNoise.frequency = 0.035
	detailNoise.fractal_octaves = 3

	# Create chunk container
	terrainContainer = Node3D.new()
	terrainContainer.name = TERRAIN_NODE_NAME
	add_child(terrainContainer)

	updateChunks()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if player == null:
		return

	# Find player's current chunk
	currentPlayerChunk = getChunkCoordinates(player.global_position)

	# Only update chunks when player enters another chunk
	if currentPlayerChunk != lastPlayerChunk:
		lastPlayerChunk = currentPlayerChunk
		updateChunks()

	# Generate queued chunks gradually
	generationTimer += delta

	if generationTimer >= 0.05:
		generationTimer = 0.0

		generatePendingChunks()


func getChunkCoordinates(worldPosition: Vector3) -> Vector2i:
	return Vector2i(
		floori(worldPosition.x / chunkSize),
		floori(worldPosition.z / chunkSize)
	)


func updateChunks() -> void:
	var requiredChunks: Dictionary = {}

	# Find chunks around player
	for z in range(-renderDistance, renderDistance + 1):
		for x in range(-renderDistance, renderDistance + 1):
			var chunkPosition: Vector2i = currentPlayerChunk + Vector2i(x, z)

			requiredChunks[chunkPosition] = true

	# Unload distant chunks
	for chunkPosition in loadedChunks.keys():
		var distance: int = maxi(
			absi(chunkPosition.x - currentPlayerChunk.x),
			absi(chunkPosition.y - currentPlayerChunk.y)
		)

		if distance > unloadDistance:
			var chunk = loadedChunks[chunkPosition]

			chunk.queue_free()
			loadedChunks.erase(chunkPosition)

	# Remove obsolete queued chunks
	var newPending: Array[Vector2i] = []

	for chunkPosition in pendingChunks:
		if requiredChunks.has(chunkPosition) and not loadedChunks.has(chunkPosition):
			newPending.append(chunkPosition)

	pendingChunks = newPending

	# Queue missing chunks
	for chunkPosition in requiredChunks.keys():
		if not loadedChunks.has(chunkPosition):
			if not pendingChunks.has(chunkPosition):
				pendingChunks.append(chunkPosition)


func generatePendingChunks() -> void:
	var generatedCount: int = 0

	while not pendingChunks.is_empty() and generatedCount < chunksPerFrame:
		# Prioritize chunks nearest to player
		pendingChunks.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool:
				return a.distance_squared_to(currentPlayerChunk) < b.distance_squared_to(currentPlayerChunk)
		)

		var chunkPosition: Vector2i = pendingChunks.pop_front()

		# Skip chunks no longer needed
		var distance: int = maxi(
			absi(chunkPosition.x - currentPlayerChunk.x),
			absi(chunkPosition.y - currentPlayerChunk.y)
		)

		if distance > renderDistance:
			continue

		if not loadedChunks.has(chunkPosition):
			var chunk = generateChunk(chunkPosition)

			terrainContainer.add_child(chunk)
			loadedChunks[chunkPosition] = chunk

		generatedCount += 1


func generateChunk(chunkPosition: Vector2i) -> Node3D:
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var resolution: int = maxi(1, int(round(chunkSize / cellSize)))
	var step: float = chunkSize / resolution

	# Generate vertices
	for z in range(resolution + 1):
		for x in range(resolution + 1):
			# Global coordinates ensure seamless noise
			var worldX: float = chunkPosition.x * chunkSize + x * step
			var worldZ: float = chunkPosition.y * chunkSize + z * step

			# Noise
			var mainHeight: float = noise.get_noise_2d(worldX, worldZ)
			var detailHeight: float = detailNoise.get_noise_2d(worldX, worldZ)

			var distanceFromOrigin: float = Vector2(worldX, worldZ).length()
			
			var growth: float = clamp(distanceFromOrigin / maxf(growthDistance, 0.001), 0.0, 1.0)
			growth = pow(growth, growthSharpness)
			
			var heightMultiplier: float = lerpf(minimumHeightMultiplier, 1.0, growth)
			var height: float = (mainHeight * heightScale + detailHeight * detailScale) * heightMultiplier
			var tint: float = 0.9 + detailHeight * 0.12
			surface.set_color(Color(0.20, 0.42, 0.14) * tint)
			surface.set_uv(Vector2(float(x) / resolution, float(z) / resolution))
			surface.add_vertex(Vector3(x * step, height, z * step))
	
	var rowSize: int = resolution + 1
	
	for z in range(resolution):
		for x in range(resolution):
			var a: int = z * rowSize + x
			var b: int = a + 1
			var c: int = a + rowSize
			var d: int = c + 1
			
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(c)
			
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(c)
	
	surface.generate_normals()
	var terrainMesh: ArrayMesh = surface.commit()
	var chunk = Node3D.new()
	chunk.name = "Chunk_%d_%d" % [chunkPosition.x, chunkPosition.y]
	
	chunk.position = Vector3(chunkPosition.x * chunkSize, 0.0, chunkPosition.y * chunkSize)
	
	var meshInstance = MeshInstance3D.new()
	meshInstance.name = "TerrainMesh"
	meshInstance.mesh = terrainMesh
	
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	
	meshInstance.material_override = material
	chunk.add_child(meshInstance)
	
	var terrainBody = StaticBody3D.new()
	terrainBody.name = "TerrainBody"
	chunk.add_child(terrainBody)
	
	var collision = CollisionShape3D.new()
	collision.name = "TerrainCollision"
	
	var collisionShape = ConcavePolygonShape3D.new()
	collisionShape.set_faces(terrainMesh.get_faces())
	
	collision.shape = collisionShape
	terrainBody.add_child(collision)
	
	return chunk


func clearTerrain() -> void:
	pendingChunks.clear()
	
	for chunk in loadedChunks.values():
		chunk.queue_free()
	
	loadedChunks.clear()
	
	if is_instance_valid(terrainContainer):
		terrainContainer.queue_free()
	
	terrainContainer = null
