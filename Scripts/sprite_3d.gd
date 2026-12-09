
extends Sprite3D

@onready var parentMesh = get_parent() as MeshInstance3D

var images = []

func _ready():
	load_images()
	
	if images.is_empty():
		return
	
	texture = load(images.pick_random())
	fit_to_parent()


func load_images():
	var folder = DirAccess.open("res://Images/TV images/")
	
	if folder == null:
		return
	
	folder.list_dir_begin()
	var fileName = folder.get_next()
	
	while fileName != "":
		if not folder.current_is_dir():
			if fileName.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"]:
				images.append("res://Images/TV images/" + fileName)
		
		fileName = folder.get_next()
	
	folder.list_dir_end()


func fit_to_parent():
	if texture == null or parentMesh == null:
		return
	
	var meshSize = parentMesh.mesh.get_aabb().size
	var imageSize = texture.get_size()
	var scaleX = meshSize.z / imageSize.x
	var scaleY = meshSize.y / imageSize.y
	
	pixel_size = min(scaleX, scaleY)
