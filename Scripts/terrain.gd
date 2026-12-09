
extends Node3D

@export var seed: int = 12345
@export_range(50, 100000, 10) var terrain_size: float = 300.0
@export_range(20, 300, 1) var resolution: int = 160
@export var height_scale: float = 18.0
@export var detail_scale: float = 3.0

func _ready():
	generate_terrain()


func generate_terrain():
	
	var noise = FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.5
	
	var detail_noise = FastNoiseLite.new()
	detail_noise.seed = seed + 1000
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail_noise.frequency = 0.035
	detail_noise.fractal_octaves = 3
	
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var step_size = terrain_size / resolution
	
	
	for z in range(resolution + 1):
		for x in range(resolution + 1):
			var world_x = (x * step_size) - terrain_size / 2
			var world_z = (z * step_size) - terrain_size / 2
			
			var main_height = noise.get_noise_2d(world_x, world_z)
			var detail_height = detail_noise.get_noise_2d(world_x, world_z)
			
			var height = (main_height * height_scale) + (detail_height * detail_scale)
			
			var position = Vector3(world_x, height, world_z)
			
			var tint = 0.9 + detail_height * 0.12
			surface.set_color(Color(0.20, 0.42, 0.14) * tint)
			surface.add_vertex(position)
	
	for z in range(resolution):
		for x in range(resolution):
			var a = z * (resolution + 1) + x
			var b = a + 1
			var c = a + resolution + 1
			var d = c + 1
			
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(c)
			
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(c)
	
	surface.generate_normals()
	var terrain_mesh = surface.commit()
	
	
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = terrain_mesh
	
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	
	mesh_instance.material_override = material
	add_child(mesh_instance)
	
	var body = StaticBody3D.new()
	add_child(body)
	
	var collision = CollisionShape3D.new()
	var shape = ConcavePolygonShape3D.new()
	shape.set_faces(terrain_mesh.get_faces())
	
	collision.shape = shape
	body.add_child(collision)
