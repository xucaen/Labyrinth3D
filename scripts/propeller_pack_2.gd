extends CharacterBody3D

# --- Movement & Flight ---
@export var max_horizontal_flight: float = 4.0
@export var max_vertical_fall: float = 14.0
@export var max_vertical_flight: float = 6.0
@export var look_sensitivity: float = 0.05
@export var jump_velocity: float = 4.5
@export var jetpack_thrust: float = 22.0
@export var gravity: float = 9.8

# --- Energy ---
@export var MAX_ENERGY: float = 100.0
@export var energy_increment: float = 5.0
@export var energy_drain_rate: float = 15.0
var energy: float = 100.0

# --- Weapons & Projectile Pool ---
@export var Grenade_Range := 15.0
@export var overheat_time: float = 2.0
const BULLET_SCENE = preload("res://assets/Grenade_1.tscn")
const POOL_SIZE = 6 # Total bullets available
var fire_cooldown: float = 0.5 # Seconds between large caliber shots
var time_since_last_shot: float = 0.0
var bullet_pool: Array[Node3D] = []
var pool_index: int = 0
var is_overheated: bool = false

# --- HUD & UI ---
const PROP_HUD_SCENE = preload("res://UI/PropellerpackHUD.tscn")
var active_hud: Control = null
var reticle_active: TextureRect = null

# --- Occupancy & Player State ---
var is_occupied: bool = false
var player_ref: CharacterBody3D = null
var can_enter: bool = false

# --- Node References ---
@onready var propellerPack_camera: Camera3D = $wearablePack/Camera3D
@onready var muzzle_r: Marker3D = $wearablePack/gunnode/gunMesh/gunMark

func _ready() -> void:
	# Hide the radar blips (layer 20) from this camera
	propellerPack_camera.set_cull_mask_value(20, false)
	# Create the bullets ahead of time
	for i in range(POOL_SIZE):
		var b = BULLET_SCENE.instantiate()
		b.visible = false
		b.set_process(false) # Stop it from moving while in the pool
		get_tree().root.add_child.call_deferred(b)
		bullet_pool.append(b)
	
func _physics_process(delta: float) -> void:
	# 1. HANDLE INPUT/LOGIC BASED ON STATE
	if not is_occupied:
		_check_for_entry()
		# Zero out horizontal velocity when empty so it doesn't slide forever
		velocity.x = move_toward(velocity.x, 0, max_horizontal_flight)
		velocity.z = move_toward(velocity.z, 0, max_horizontal_flight)
	else:
		_handle_movement(delta)
		_handle_weapon(delta)
		_handle_look_left_right(delta)
		_handle_look_up_down(delta)
		_check_for_exit()

	# 2. APPLY GRAVITY (ALWAYS)
	if not is_on_floor():
		velocity.y -= gravity * delta
	
	# 3. TERMINAL VELOCITY CLAMP
	velocity.y = clamp(velocity.y, -max_vertical_fall, max_vertical_flight)

	# 4. FINAL EXECUTION
	move_and_slide()

func _handle_weapon(delta: float) -> void:
		# WEAPON
	time_since_last_shot += delta

	var fire_button = Input.is_joy_button_pressed(0, JOY_BUTTON_A)
	if fire_button and time_since_last_shot >= fire_cooldown:
		fire_weapons()
		time_since_last_shot = 0.0
		
		
func _handle_movement(delta: float) -> void:
	var input_vector := Vector3.ZERO
	input_vector.x = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	input_vector.z = Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)

	var trigger_val = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	var is_trigger_pressed = trigger_val > 0.2 

	# JUMP & JETPACK
	var motor: Node3D = $wearablePack/PropellorMotor	
	if is_on_floor():
		motor.rotation.y = 0
		if is_trigger_pressed:
			velocity.y = jump_velocity
	else:
		if is_trigger_pressed:
			if energy > 0.0:
				
				velocity.y += jetpack_thrust * delta
				energy = max(energy - energy_drain_rate * delta, 0.0)
				motor.rotation.y += jetpack_thrust * delta
		else:
			motor.rotation.y -= jetpack_thrust * delta
	active_hud.get_node("Energy progressbar").value = energy
	#slowly recharge the energy
	if not is_trigger_pressed:
		energy = min(energy + energy_increment * delta, MAX_ENERGY)
		
		
	# HORIZONTAL MOVEMENT
	var move_dir = (global_transform.basis * Vector3(input_vector.x, 0, input_vector.z)).normalized()
	if input_vector.length() > 0.1:
		velocity.x = move_dir.x * max_horizontal_flight
		velocity.z = move_dir.z * max_horizontal_flight
	else:
		velocity.x = move_toward(velocity.x, 0, max_horizontal_flight)
		velocity.z = move_toward(velocity.z, 0, max_horizontal_flight)
		


# --- HELPER FUNCTIONS ---

func _handle_look_left_right(delta: float) -> void:
	var look_x := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if abs(look_x) > 0.1:
		rotation.y -= look_x * look_sensitivity

func _handle_look_up_down(delta: float) -> void:
	var look_y := -Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	var cam = propellerPack_camera # Use the onready ref
	if cam and abs(look_y) > 0.1:
		cam.rotation.x = clamp(cam.rotation.x - (look_y * look_sensitivity), -1.4, 1.4)

func _check_for_entry() -> void:
	if can_enter and Input.is_action_just_pressed("ui_accept"):
		enter_propellerPack()

func _check_for_exit() -> void:
	if Input.is_action_just_pressed("ui_accept"):
		exit_propellerPack()

func enter_propellerPack() -> void:
	is_occupied = true
	player_ref.visible = false
	player_ref.process_mode = Node.PROCESS_MODE_DISABLED
	
	var hud_socket = HUD._get_node("Vehicle HUD Socket")
	if hud_socket:
		active_hud = PROP_HUD_SCENE.instantiate()
		hud_socket.add_child(active_hud)
		reticle_active = active_hud.get_node_or_null("Grenade Reticle") as TextureRect

	propellerPack_camera.make_current()
	

func exit_propellerPack() -> void:
	is_occupied = false
	player_ref.visible = true
	player_ref.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(active_hud):
		active_hud.queue_free()
		active_hud = null	
		
	$Area3D.monitoring = false
	$Area3D.monitoring = true
	
	player_ref.global_position = global_position + Vector3.UP * 5.0
	var p_cam = player_ref.find_child("Camera3D")
	if p_cam: 
		p_cam.make_current()
	reticle_active = null

func _on_area_3d_body_entered(body: Node3D) -> void:
	if body.name == "Player":
		player_ref = body as CharacterBody3D
		can_enter = true
		
		HUD.set_message("🎯Press Space Bar to Enter")

func _on_area_3d_body_exited(body: Node3D) -> void:
	if body == player_ref:
		can_enter = false
	HUD.clear_message()


func fire_weapons() -> void:
	if is_overheated:
		HUD.set_message("Launcher Overheated!🔥")
		return
	# Try to fire from both muzzles
	var shot_fired_r = attempt_shot(muzzle_r)

	# If we've looped through the pool and nothing was available
	if not shot_fired_r:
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
	bullet.add_collision_exception_with(self)
	bullet.visible = true
	bullet.set_process(true)
	if bullet.has_method("reset_bullet"):
		bullet.reset_bullet(_reticle_target())

func trigger_overheat() -> void:
	is_overheated = true
	await get_tree().create_timer(overheat_time).timeout
	is_overheated = false
	
	
func _reticle_target() -> Vector3:
	var screen_pos := get_viewport().get_visible_rect().size / 2.0
	if is_instance_valid(reticle_active):
		screen_pos = reticle_active.get_global_rect().get_center()

	var from := propellerPack_camera.project_ray_origin(screen_pos)
	var to := from + propellerPack_camera.project_ray_normal(screen_pos) * Grenade_Range

	var query := PhysicsRayQueryParameters3D.create(from, to)
	var ignore: Array[RID] = [get_rid()]
	for b in bullet_pool:
		ignore.append(b.get_rid())
	query.exclude = ignore

	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else to	
