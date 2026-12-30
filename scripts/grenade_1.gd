extends RigidBody3D
 
@export var lifetime: float = 7.0
var age: float = 0.0 


func _ready() -> void:
	despawn() # start out free in the pool


func _process(delta: float) -> void:
	# Despawn logic based on distance from start
	age += delta
	if age >= lifetime:
		explode()
		
func despawn():
	visible = false
	set_process(false) # This "frees" it up for the ship's list check


func reset_bullet() -> void:
	age = 0.0
	visible = true
	freeze = false
	angular_velocity = Vector3.ZERO
	var forward := -global_transform.basis.z  # muzzle's facing
	forward.y = 0.0
	linear_velocity = (forward.normalized() + Vector3.UP).normalized() * 8.0  # 45 degrees up
	
func explode():
	if visible: # no sound if already gone
		$AudioStreamPlayer3D.play()
	despawn()
