extends Camera3D

@export var radar_layer: int = 20 # Pick any unused layer from 1-20
@export var blip_color: Color = Color(0.0, 1.0, 0.3)
@export var blip_size: float = 5.0

var tracked_bodies: Dictionary = {} # CharacterBody3D -> MeshInstance3D

func _ready() -> void:
	# Configure camera to only see the dedicated radar layer
	cull_mask = 1 << (radar_layer - 1)
	
	# Find existing CharacterBody3D nodes and listen for new ones
	_scan_tree(get_tree().root)
	get_tree().node_added.connect(_on_node_added)

func _scan_tree(node: Node) -> void:
	if node is CharacterBody3D:
		_add_blip(node)
	for child in node.get_children():
		_scan_tree(child)

func _on_node_added(node: Node) -> void:
	if node is CharacterBody3D:
		_add_blip(node)

func _add_blip(body: CharacterBody3D) -> void:
	if tracked_bodies.has(body):
		return
		
	var blip := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = blip_size * 0.5
	sphere.height = blip_size
	blip.mesh = sphere
	
	# Unlit material so it renders at 100% brightness regardless of scene lighting
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = blip_color
	blip.material_override = mat
	
	# Render ONLY on the radar layer (invisible to main player camera)
	blip.layers = 1 << (radar_layer - 1)
	
	body.add_child(blip)
	tracked_bodies[body] = blip
