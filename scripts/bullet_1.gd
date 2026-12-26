extends Node3D

@export var speed: float = 150.0  
@export var lifetime: float = 6.0  # seconds
var age: float = 0.0
@onready var start_position: Vector3 = global_position

func _ready() -> void:  # runs once, when the bullet enters the scene
	$area3d.body_entered.connect(_on_body_entered) 
	
	
func reset_bullet():
	start_position = global_position
	age = 0.0


func _process(delta: float) -> void:
	# This moves the bullet forward relative to its own local orientation
	# It doesn't rotate the bullet; it just reads the existing direction
	var forward_vector = -global_transform.basis.z
	global_position += forward_vector * speed * delta

	# Despawn logic based on distance from start
	age += delta
	if age >= lifetime:
		despawn()
		

func _on_body_entered(body: Node):
	# Standard cleanup on hit
	if body.has_method("take_damage"):
		print("  HIT: damaging ", body.name);
		body.take_damage(1)
		despawn()
	elif not body is CharacterBody3D:
		despawn()

func despawn():
	print(name, " fired from ", start_position, " ended at ", global_position)
	visible = false
	set_process(false) # This "frees" it up for the ship's list check
	global_position = Vector3(0, -100, 0) # Move it out of view just in case
