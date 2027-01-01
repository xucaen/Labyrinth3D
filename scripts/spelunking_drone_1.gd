extends CharacterBody3D

@export_group("AI Stats")
@export var explosion_scene: PackedScene
@export var speed: float = 4.0            # Ground walking speed
@export var rotation_speed: float = 6.0
@export var attack_range: float = 15.0
@export var stop_distance: float = 3.0
@export var health: float = 1
@export var patrol_radius: float = 5.0

@export_group("Wind-Up Animation")
@export var stride_frequency: float = 4.5 # Cycles per meter traveled
@export var stride_length: float = 0.18
@export var step_height: float = 0.08
@export var body_wobble: float = 0.08

# Node references matched to your .tscn hierarchy
@onready var body: MeshInstance3D = $Body_MeshInstance3D
@onready var feet_container: Node3D = $Body_MeshInstance3D/FEET
@onready var left_foot: MeshInstance3D = $Body_MeshInstance3D/FEET/LeftFoot
@onready var right_foot: MeshInstance3D = $Body_MeshInstance3D/FEET/RightFoot
@onready var muzzle_left: Marker3D = $Body_MeshInstance3D/Turrets/BALLJOINT/CANNON/BulletSpawn
@onready var muzzle_right: Marker3D = $Body_MeshInstance3D/Turrets/BALLJOINT2/CANNON/BulletSpawn

enum State { PATROL, ATTACK }
var current_state: State = State.PATROL
var target: Node3D = null

var home_point: Vector3 = Vector3.ZERO
var patrol_angle: float = 0.0
var walk_cycle: float = 0.0

var left_start_pos: Vector3
var right_start_pos: Vector3
var body_start_y: float

func _ready() -> void:
	home_point = global_position
	patrol_angle = randf() * TAU
	
	# Save initial positions from your scene
	left_start_pos = left_foot.position
	right_start_pos = right_foot.position
	body_start_y = body.position.y

func _physics_process(delta: float) -> void:
	# Apply gravity so the bot stays grounded
	if not is_on_floor():
		velocity += get_gravity() * delta

	match current_state:
		State.PATROL:
			_process_patrol(delta)
		State.ATTACK:
			_process_attack(delta)

	move_and_slide()
	_animate_windup_walk(delta)

# --- STATE BEHAVIORS ---

func _process_patrol(delta: float) -> void:
	patrol_angle += delta * 0.6
	var offset := Vector3(cos(patrol_angle), 0.0, sin(patrol_angle)) * patrol_radius
	var target_pos := home_point + offset
	
	_move_toward_point(target_pos, speed * 0.6, delta)

func _process_attack(delta: float) -> void:
	if not is_instance_valid(target):
		current_state = State.PATROL
		return

	var flat_target := Vector3(target.global_position.x, global_position.y, target.global_position.z)
	var dist := global_position.distance_to(flat_target)

	if dist > stop_distance:
		_move_toward_point(flat_target, speed, delta)
	else:
		# Stop walking and face the target to shoot
		velocity.x = move_toward(velocity.x, 0.0, speed * 5.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 5.0 * delta)
		_smooth_look_at_flat(flat_target, delta)

	if dist <= attack_range:
		# _attempt_fire()
		pass

func _move_toward_point(target_pos: Vector3, move_speed: float, delta: float) -> void:
	var flat_target := Vector3(target_pos.x, global_position.y, target_pos.z)
	var dir := (flat_target - global_position)
	dir.y = 0.0
	
	if dir.length_squared() < 0.01:
		velocity.x = 0.0
		velocity.z = 0.0
		return

	dir = dir.normalized()
	_smooth_look_at_flat(flat_target, delta)

	# Walk forward in the direction the bot is facing (-Z)
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	velocity.x = forward.x * move_speed
	velocity.z = forward.z * move_speed

func _smooth_look_at_flat(target_pos: Vector3, delta: float) -> void:
	var flat_target := Vector3(target_pos.x, global_position.y, target_pos.z)
	if global_position.distance_squared_to(flat_target) < 0.001:
		return
	var target_transform := global_transform.looking_at(flat_target, Vector3.UP)
	global_transform.basis = global_transform.basis.slerp(target_transform.basis, rotation_speed * delta)

# --- TOMY WIND-UP ANIMATION ---

func _animate_windup_walk(delta: float) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	
	if horizontal_speed > 0.05:
		# Advance cycle proportional to actual ground speed
		walk_cycle += horizontal_speed * stride_frequency * delta
		
		# Alternating oval shuffle (-Z is forward in Godot)
		left_foot.position.z = left_start_pos.z - sin(walk_cycle) * stride_length
		left_foot.position.y = left_start_pos.y + max(0.0, cos(walk_cycle)) * step_height
		
		right_foot.position.z = right_start_pos.z - sin(walk_cycle + PI) * stride_length
		right_foot.position.y = right_start_pos.y + max(0.0, cos(walk_cycle + PI)) * step_height
		
		# Rock the body side-to-side and bounce slightly
		var tilt := sin(walk_cycle) * body_wobble
		body.rotation.z = tilt
		body.position.y = body_start_y + abs(cos(walk_cycle)) * (step_height * 0.25)
		
		# Keep the feet flat on the floor even though they are parented to Body_MeshInstance3D
		feet_container.rotation.z = -tilt
	else:
		# Smoothly return to neutral stance when stopped
		left_foot.position = left_foot.position.lerp(left_start_pos, 10.0 * delta)
		right_foot.position = right_foot.position.lerp(right_start_pos, 10.0 * delta)
		body.rotation.z = lerp(body.rotation.z, 0.0, 10.0 * delta)
		body.position.y = lerp(body.position.y, body_start_y, 10.0 * delta)
		feet_container.rotation.z = lerp(feet_container.rotation.z, 0.0, 10.0 * delta)

# --- HEALTH & DEATH ---

func take_damage(amount: float) -> void:
	if health <= 0:
		return
	health -= amount
	print(name, " took ", amount, " damage, health now ", health)
	if health <= 0:
		_die()

func _die() -> void:
	if explosion_scene:
		var explosion = explosion_scene.instantiate()
		get_parent().add_child(explosion)
		explosion.global_position = global_position
	queue_free()
