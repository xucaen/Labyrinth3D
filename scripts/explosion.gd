extends Node3D

@onready var mesh: MeshInstance3D = $MeshInstance3D

func _ready() -> void:
	# Make a unique copy of the material so multiple explosions don't fade together
	var mat := mesh.get_active_material(0).duplicate() as StandardMaterial3D
	mesh.set_surface_override_material(0, mat)
	$AudioStreamPlayer3D.play()
	# Grow the sphere and fade it out over 0.35 seconds, then delete it
	var tween := create_tween().set_parallel(true)
	tween.tween_property(mesh, "scale", Vector3.ONE * 12.0, 0.35)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(queue_free)
