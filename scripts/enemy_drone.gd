#res://scripts/enemy_drone.gd
extends CharacterBody3D

@export_group("AI Stats")
@export var explosion_scene: PackedScene
@export var speed: float = 60.0
@export var rotation_speed: float = 4.0
@export var attack_range: float = 80.0
@export var stop_distance: float = 15.0

@export var health: int = 1

@onready var muzzle: Marker3D = $BulletSpawn

@export_group("Attack Run")
@export var break_distance: float = 30.0 # How close before peeling off
@export var extend_distance: float = 200.0 # How far before turning back
@export var extend_time: float = 60.0 # Turn back anyway after this many seconds
@export var turn_speed: float = 15.0 # Flying speed during the turn
@export var turn_rate: float = 1.8 # Radians per second (lower = wider arc)
@export var acceleration: float = 60.0

# --- AI LOGIC ---
enum Run { APPROACH, BREAK_AWAY, TURN }
var run_phase: Run = Run.APPROACH
var break_direction: Vector3 = Vector3.FORWARD
var break_timer: float = 0.0
var current_speed: float = 0.0
enum State { ATTACK, PATROL }
var current_state: State = State.PATROL

var target: Node3D = null
var home_point: Vector3 = Vector3.ZERO
var patrol_angle: float = 0.0

func _ready() -> void:
	home_point = global_position
	patrol_angle = randf() * TAU # Randomize start phase so they don't sync up

func _physics_process(delta: float) -> void:
	match current_state:
		State.ATTACK:
			_process_attack(delta)
		State.PATROL:
			_process_patrol(delta)

	move_and_slide()

# --- STATE BEHAVIORS ---

func _process_attack(delta: float):
	if not is_instance_valid(target):
		current_state = State.PATROL
		return

	var to_target = target.global_position - global_position
	var dist = to_target.length()
	var forward = -global_transform.basis.z.normalized()
	var wanted_speed = speed

	match run_phase:
		Run.APPROACH:
			_steer_toward(to_target.normalized(), delta)
			if dist < break_distance:
				# Pick a random side to swerve past on
				var side = global_transform.basis.x * [-1.0, 1.0].pick_random()
				var lift = global_transform.basis.y * randf_range(-0.5, 0.5)
				break_direction = (forward + side + lift).normalized()
				break_timer = 0.0
				run_phase = Run.BREAK_AWAY

		Run.BREAK_AWAY:
			# Quick swerve, then fly straight on past
			_steer_toward(break_direction, delta * 2.0)
			break_timer += delta
			if dist > extend_distance or break_timer > extend_time:
				run_phase = Run.TURN

		Run.TURN:
			wanted_speed = turn_speed
			_steer_toward(to_target.normalized(), delta)
			if forward.dot(to_target.normalized()) > 0.95:
				run_phase = Run.APPROACH

	# Always fly where the nose points, so turns become arcs
	current_speed = move_toward(current_speed, wanted_speed, acceleration * delta)
	velocity = -global_transform.basis.z.normalized() * current_speed

	# Fire Logic check
	if run_phase == Run.APPROACH and dist < attack_range:
		if forward.dot(to_target.normalized()) > 0.85:
			# _attempt_fire()
			pass

func _steer_toward(direction: Vector3, delta: float):
	var forward = -global_transform.basis.z.normalized()
	var angle = forward.angle_to(direction)
	if angle < 0.001:
		return
	var axis = forward.cross(direction)
	if axis.length_squared() < 0.000001:
		axis = global_transform.basis.y # Target is directly behind
	global_rotate(axis.normalized(), min(angle, turn_rate * delta))

func _process_patrol(delta: float):
	# FIX 1: Local Wander/Orbit
	patrol_angle += delta * 0.8 # Rotation speed around home
	
	var offset = Vector3(cos(patrol_angle), 0, sin(patrol_angle)) * 12.0
	var target_pos = home_point + offset

	_smooth_look_at(target_pos, delta)
	
	# Move toward the patrol point with a bit of "drift"
	var dir = (target_pos - global_position).normalized()
	var desired_velocity = dir * (speed * 0.4) 
	velocity = velocity.lerp(desired_velocity, 5.0 * delta)

# --- HELPER FUNCTIONS ---

func _smooth_look_at(target_pos: Vector3, delta: float):
	if global_position.distance_squared_to(target_pos) < 0.1:
		return
	var look_transform = global_transform.looking_at(target_pos, Vector3.UP)
	global_transform.basis = global_transform.basis.slerp(look_transform.basis, rotation_speed * delta)

func take_damage(amount: int) -> void:
	if health <= 0:
		return # Already dead, so extra hits don't spawn extra explosions

	health -= amount
	print(name, " took ", amount, " damage, health now ", health)
	if health <= 0:
		_die()

func _die() -> void:
	if explosion_scene:
		var explosion = explosion_scene.instantiate()
		get_parent().add_child(explosion) # Not a child of the drone, or it gets freed too
		explosion.global_position = global_position
		
	queue_free()
		
