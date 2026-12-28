class_name HUD
extends RefCounted

static var _cache: Dictionary = {}

static func _get_node(node_name: String) -> Node:
	# Return the cached node if it still exists in the active scene
	if _cache.has(node_name) and is_instance_valid(_cache[node_name]):
		return _cache[node_name]
		
	var tree := Engine.get_main_loop() as SceneTree
	if not tree or not tree.current_scene:
		return null
		
	var node := tree.current_scene.find_child(node_name, true, false)
	if node:
		_cache[node_name] = node
	return node
	
	
static func set_message(text: String) -> void:
	var msg := _get_node("Message RichTextLabel") as RichTextLabel
	if msg:
		msg.text = text	

static func clear_message() -> void:
	HUD.set_message("")


	
	
	
	
	
