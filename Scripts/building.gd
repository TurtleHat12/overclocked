extends RigidBody3D

func _ready():
	var filler = get_node_or_null("CollisionShape3D")
	if filler:
		filler.queue_free()
	
	var statics: Array[StaticBody3D] = []
	_collect_statics(self, statics)
	
	for body in statics:
		for child in body.get_children():
			if child is CollisionShape3D:
				var xf: Transform3D = child.global_transform
				body.remove_child(child)
				add_child(child)
				child.global_transform = xf
		body.collision_layer = 0
		body.collision_mask = 0
	
	var attached: Array[RigidBody3D] = []
	_collect_rigids(self, attached)
	for rb in attached:
		add_collision_exception_with(rb)


func _collect_statics(node: Node, out: Array[StaticBody3D]):
	for c in node.get_children():
		if c is StaticBody3D:
			out.append(c)
		_collect_statics(c, out)


func _collect_rigids(node: Node, out: Array[RigidBody3D]):
	for c in node.get_children():
		if c is RigidBody3D:
			out.append(c)
		_collect_rigids(c, out)
