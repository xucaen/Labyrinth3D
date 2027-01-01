extends RigidBody3D
 
@export var lifetime: float = 4.0
@export var minimum_impact_speed: float = 2.0 
@export var minimum_rolling_speed: float = 0.5
var current_speed: float = 0.0 
var time_without_contact: float = 0.0
@export var explosion_radius: float = 5.0
@export_range(0.01, 0.99, 0.01) var explosion_damage: float = 0.5

var age: float = 0.0 


func _ready() -> void:
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	contact_monitor = true
	max_contacts_reported = 4
	despawn() # start out free in the pool
	
	body_entered.connect(_on_body_entered) 


func _process(delta: float) -> void:
	# Despawn logic based on distance from start
	current_speed = linear_velocity.length()
	age += delta
	if age >= lifetime:
		explode()
		return
		
	if get_contact_count() > 0:
		time_without_contact = 0.0
	else:
		time_without_contact += delta
		
	if time_without_contact < 0.1 and current_speed > minimum_rolling_speed:
		movement()

		


func _on_body_entered(body: Node):
	if not visible:
		return
	#print(body.name, "  age: ", age)
	if current_speed > minimum_impact_speed:
		impact()


func despawn():
	visible = false
	freeze = true
	set_process(false) # This "frees" it up 
	$CollisionShape3D.set_deferred("disabled", true)


func reset_bullet(target: Vector3) -> void:
	age = 0.0
	time_without_contact = 1.0 #tells the grenade it's in the air, this avoids playing sound as it leavs the launcher
	visible = true
	freeze = false
	angular_velocity = Vector3.ZERO
	linear_velocity = _launch_velocity(target)
	$CollisionShape3D.set_deferred("disabled", false)
	
	
func _launch_velocity(target: Vector3) -> Vector3:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity") * gravity_scale
	var offset := target - global_position
	var time := clampf(offset.length() / 15.0, 0.45, 1.2)  # flight time
	return offset / time + Vector3.UP * 0.5 * g * time
	
	
func explode():
	if visible: # no sound if already gone
		$ExplosionAudioStreamPlayer3D.play()
		flash()
		_apply_explosion_damage()
	despawn()

func movement():
	if visible and not $MovementAudioStreamPlayer3D.playing:
		$MovementAudioStreamPlayer3D.play()
		
func impact():
	if visible and not $ImpactAudioStreamPlayer3D.playing:
		$ImpactAudioStreamPlayer3D.play()
		
		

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

func _apply_explosion_damage() -> void:
	var space_state := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = explosion_radius

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = [get_rid()]

	var results := space_state.intersect_shape(query, 32)
	var damaged := {} # deduplicate multi-shape colliders

	for hit in results:
		var collider: Object = hit.get("collider")
		if collider == null or damaged.has(collider):
			continue
		damaged[collider] = true

		var target := collider as Node3D
		if target == null:
			continue

		var distance := global_position.distance_to(target.global_position)
		var falloff := clampf(1.0 - (distance / explosion_radius), 0.25, 1.0)
		var final_damage := minf(explosion_damage * falloff, 0.99)

		if target.has_method("take_damage"):
			target.take_damage(final_damage)
