# res://scripts/spaceFighter.gd
extends CharacterBody3D

@export_group("Flight Stats")
@export var max_thrust: float = 1200.0
@export var acceleration: float = 80.0
@export var friction_drag: float = 2.0
@export var gravity: float = 9.8

@export_group("Rotation")
@export var turn_speed: float = 2.5
@export var pitch_speed: float = 2.0

# --- INTERACTION VARIABLES ---
var current_thrust_power: float = 0.0
var is_occupied: bool = false
var player_ref: CharacterBody3D = null
var can_enter: bool = false

# --- NODES ---

@onready var ship_camera: Camera3D = $Fusalage/FighterCam
@onready var starfighter_reticle = $Fusalage/FighterCam/ReticleSpaceFighter

# --- WEAPONS ---
const BULLET_SCENE = preload("res://assets/Bullet_1.tscn")
@onready var muzzle_r: Marker3D = $Fusalage/Turrets/turret_R/meshCyl/BulletSpawn
@onready var muzzle_l: Marker3D = $Fusalage/Turrets/turret_L/meshCyl/BulletSpawn
@export var overheat_time: float = 2.0

var fire_cooldown: float = 0.5 # Seconds between large caliber shots
var time_since_last_shot: float = 0.0
const POOL_SIZE = 20 # Total bullets available
var bullet_pool: Array[Node3D] = []
var pool_index: int = 0
var is_overheated: bool = false

func _ready() -> void:
	# Create the bullets ahead of time
	for i in range(POOL_SIZE):
		var b = BULLET_SCENE.instantiate()
		b.visible = false
		b.set_process(false) # Stop it from moving while in the pool
		get_tree().root.add_child.call_deferred(b)
		bullet_pool.append(b)


func _physics_process(delta: float) -> void:
	if not is_occupied:
		if not is_on_floor():
			velocity.y -= gravity * delta
			move_and_slide()
		_check_for_entry()
		return

	_handle_flight_logic(delta)
	_check_for_exit()
	move_and_slide()

func _handle_flight_logic(delta: float) -> void:
	# --- INPUT ---
	var throttle_input = -Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	var pitch_input = Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	var yaw_input   = -Input.get_joy_axis(0, JOY_AXIS_LEFT_X)

	var left_roll = Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)
	var right_roll = Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER)
	var roll_input = float(left_roll) - float(right_roll)

	# --- DEADZONE ---
	var deadzone = 0.15
	if abs(pitch_input) < deadzone: pitch_input = 0.0
	if abs(yaw_input) < deadzone: yaw_input = 0.0
	if abs(throttle_input) < deadzone: throttle_input = 0.0

	# --- SETTINGS ---
	var max_speed = 3000.0
	var drag = 5.0
	var roll_speed = 2.0

	var max_roll = deg_to_rad(30.0)
	var max_pitch = deg_to_rad(89.0)

	# =========================================================
	# 1. YAW (free turn, accumulative like real arcade flight)
	# =========================================================
	rotate_y(yaw_input * turn_speed * delta)

	# =========================================================
	# 2. PITCH (clamped envelope via safe rotation step)
	# =========================================================
	var pitch_step = pitch_input * turn_speed * delta
	var new_pitch = rotation.x + pitch_step
	rotation.x = clamp(new_pitch, -max_pitch, max_pitch)

	# =========================================================
	# 3. ROLL (absolute mapping, NOT accumulation)
	# =========================================================
	rotation.z = lerp(rotation.z, roll_input * max_roll, roll_speed * delta)

	# =========================================================
	# 4. FORWARD MOVEMENT
	# =========================================================
	var forward_dir = -transform.basis.z
	velocity += forward_dir * throttle_input * acceleration * delta

	# drag
	velocity = velocity.lerp(Vector3.ZERO, drag * delta)

	# clamp speed
	if velocity.length() > max_speed:
		velocity = velocity.normalized() * max_speed

	# =========================================================
	# WEAPONS
	# =========================================================
	time_since_last_shot += delta

	var rt_trigger = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	if rt_trigger > 0.5 and time_since_last_shot >= fire_cooldown:
		fire_weapons()
		time_since_last_shot = 0.0

	move_and_slide()


func _check_for_entry() -> void:
	if can_enter and Input.is_action_just_pressed("ui_accept"):
		enter_ship()

func _check_for_exit() -> void:
	if Input.is_action_just_pressed("ui_accept"):
		exit_ship()

func enter_ship() -> void:
	is_occupied = true
	player_ref.visible = false
	player_ref.process_mode = Node.PROCESS_MODE_DISABLED
	ship_camera.make_current()
	starfighter_reticle.show()

func exit_ship() -> void:
	is_occupied = false
	player_ref.visible = true
	player_ref.process_mode = Node.PROCESS_MODE_INHERIT
	
	# THE FIX: Tell the ship to look for the player again
	$Area3D.monitoring = false
	$Area3D.monitoring = true
	
	player_ref.global_position = global_position + (global_transform.basis.x * -3.0)
	
	var p_cam = player_ref.find_child("Camera3D")
	if p_cam:
		p_cam.make_current()
	
	starfighter_reticle.hide()

func _on_area_3d_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		player_ref = body as CharacterBody3D
		can_enter = true
		print("Press Space Bar to Enter") # Added print back

func _on_area_3d_body_exited(body: Node3D) -> void:
	if body == player_ref:
		can_enter = false



func fire_weapons() -> void:
	if is_overheated:
		print("Turrets Overheated!")
		return
	# Try to fire from both muzzles
	var shot_fired_r = attempt_shot(muzzle_r)
	var shot_fired_l = attempt_shot(muzzle_l)

	# If we've looped through the pool and nothing was available
	if not shot_fired_r and not shot_fired_l:
		trigger_overheat()

func attempt_shot(muzzle: Marker3D) -> bool:
	# Look for the next available bullet
	for i in range(POOL_SIZE):
		var b = bullet_pool[pool_index]
		pool_index = (pool_index + 1) % POOL_SIZE
		# If the bullet isn't active, we can use it
		if not b.is_processing():
			spawn_from_pool(b, muzzle)
			$AudioStreamPlayer2D.play()
			return true
	return false

func spawn_from_pool(bullet: Node3D, muzzle: Marker3D) -> void:
	bullet.global_transform = muzzle.global_transform
	bullet.visible = true
	bullet.set_process(true)
	if bullet.has_method("reset_bullet"):
		bullet.reset_bullet()

func trigger_overheat() -> void:
	is_overheated = true
	await get_tree().create_timer(overheat_time).timeout
	is_overheated = false
