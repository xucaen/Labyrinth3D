extends RigidBody3D
 
@export var lifetime: float = 7.0
var age: float = 0.0 


func _ready() -> void:
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	despawn() # start out free in the pool


func _process(delta: float) -> void:
	# Despawn logic based on distance from start
	age += delta
	if age >= lifetime:
		explode()
		
func despawn():
	visible = false
	freeze = true
	set_process(false) # This "frees" it up 


func reset_bullet(target: Vector3) -> void:
	age = 0.0
	visible = true
	freeze = false
	angular_velocity = Vector3.ZERO
	linear_velocity = _launch_velocity(target)
	
	
func _launch_velocity(target: Vector3) -> Vector3:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity") * gravity_scale
	var offset := target - global_position
	var time := clampf(offset.length() / 15.0, 0.45, 1.2)  # flight time
	return offset / time + Vector3.UP * 0.5 * g * time
	
	
func explode():
	if visible: # no sound if already gone
		$AudioStreamPlayer3D.play()
		flash()
	despawn()

# M80-style pop: a hard white flash that is gone almost instantly.
# It is added to the level, not the grenade, so hiding the grenade doesn't hide it.
func flash() -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.97, 0.9)
	light.light_energy = 16.0  # brightness
	light.omni_range = 12.0    # how far it reaches
	get_tree().current_scene.add_child(light)
	light.global_position = global_position + Vector3.UP * 0.3

	# A tiny white-hot point, so you can see the pop even with nothing nearby
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = 8.0

	var ball := SphereMesh.new()
	ball.radius = 0.2
	ball.height = 0.4
	ball.material = mat

	var spark := MeshInstance3D.new()
	spark.mesh = ball
	light.add_child(spark)

	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.15)  # fade out
	tween.parallel().tween_property(spark, "scale", Vector3.ZERO, 0.06)
	tween.tween_callback(light.queue_free)  # clean up
