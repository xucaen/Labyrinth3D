# res://scripts/spaceFighter.gd
extends CharacterBody3D

@export_group("My Stuff")

@export var acceleration: float = 40.0
@export var gravity: float = 9.8
# --- SETTINGS ---
@export var max_speed: float = 200.0
@export var drag: float = 5.0
@export var roll_speed: float = 2.0
@export var look_sensitivity: float = 0.05

var max_roll = deg_to_rad(30.0)
var max_pitch = deg_to_rad(89.0)


@export_group("Rotation")
@export var turn_speed: float = 2.5

# --- INTERACTION VARIABLES ---
var current_thrust_power: float = 0.0
var is_occupied: bool = false
var player_ref: CharacterBody3D = null
var can_enter: bool = false

# --- NODES ---

@onready var ship_camera: Camera3D = $Fusalage/CamYaw/CamPitch/FighterCam
# --- UI / HUD ---
const FIGHTER_HUD_SCENE = preload("res://UI/StarfighterHUD.tscn") # Update with your actual path
var active_hud: Control = null
@onready var enemy_ray: RayCast3D = $Fusalage/CamYaw/CamPitch/FighterCam/EnemyRayCast3D
var reticle_passive: TextureRect = null
var reticle_active: TextureRect = null
var reticle_tracking: TextureRect = null
var speed_progressbar: ProgressBar = null
var fdai_pivot: Node3D = null
	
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

var Targets: Array = [] # Set by npc_area_0._on_player_entered()
var reticles: Array = []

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
	_handle_look_left_right()
	_handle_look_up_down()
	if fdai_pivot:
		fdai_pivot.basis = global_basis
	_check_for_exit()
	check_for_targets()
	move_and_slide()	
	player_ref.global_position = global_position
	
	
func check_for_targets() -> void:
	if not is_occupied:      # new
		return 
	if enemy_ray:
		if enemy_ray.is_colliding():
			reticle_active.visible = true
			reticle_passive.visible = false
		else:
			reticle_active.visible = false
			reticle_passive.visible = true
	
	##TODO loop over targets and if any are closer that z=-900 put a box around it.
	var used := 0
	for drone in Targets:
		if not is_instance_valid(drone):
			continue
		var local_z: float = to_local(drone.global_position).z
		if local_z <= -10.0 and local_z >= -900.0:
			# drone is within -900 to -10 in front of the spacefighter
					
			if used >= reticles.size():
				var copy = reticle_tracking.duplicate()
				reticle_tracking.get_parent().add_child(copy)
				reticles.append(copy)
				
				
			var reticle = reticles[used]
			var screen_pos: Vector2 = ship_camera.unproject_position(drone.global_position)
			reticle.position = screen_pos - reticle_tracking.size * 0.5
			reticle.visible = true
			used += 1
			# hide any boxes not needed this frame
	for i in range(used, reticles.size()):
		reticles[i].visible = false



func _handle_flight_logic(delta: float) -> void:
	# --- INPUT ---
	var throttle_input = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	
	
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
	velocity = velocity.move_toward(Vector3.ZERO, drag * delta)
	velocity = velocity.limit_length(max_speed)

	current_thrust_power = velocity.length()
	speed_progressbar.value = current_thrust_power	
	#print("throttle: ", throttle_input, "  speed: ", current_thrust_power)



	# =========================================================
	# 5. WEAPONS
	# =========================================================
	time_since_last_shot += delta

	var fire_button = Input.is_joy_button_pressed(0, JOY_BUTTON_A)
	if fire_button and time_since_last_shot >= fire_cooldown:
		fire_weapons()
		time_since_last_shot = 0.0

	# =========================================================
	# 6. handle snap look:
	# =========================================================
	if Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK):
		snap_back()


func _check_for_entry() -> void:
	if can_enter and Input.is_action_just_pressed("ui_accept"):
		enter_ship()

func _check_for_exit() -> void:
	if Input.is_action_just_pressed("ui_accept"):
		exit_ship()

func _handle_look_left_right() -> void:
	var look_x := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var yaw_pivot := $Fusalage/CamYaw as Node3D
	if abs(look_x) > 0.1:
		yaw_pivot.rotation.y -= look_x * look_sensitivity


func _handle_look_up_down() -> void:
	var look_y := -Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	var pitch_pivot := $Fusalage/CamYaw/CamPitch as Node3D
	if abs(look_y) > 0.1:
		pitch_pivot.rotation.x -= look_y * look_sensitivity


func snap_back() -> void:
	var yaw_pivot := $Fusalage/CamYaw as Node3D
	var pitch_pivot := $Fusalage/CamYaw/CamPitch as Node3D
	yaw_pivot.rotation.y = 0.0
	pitch_pivot.rotation.x = 0.0

func enter_ship() -> void:
	is_occupied = true
	player_ref.visible = false
	player_ref.process_mode = Node.PROCESS_MODE_DISABLED
	ship_camera.make_current()
		# Find the socket in the active scene tree and attach the HUD
	var hud_socket = HUD._get_node("Vehicle HUD Socket")
	if hud_socket:
		active_hud = FIGHTER_HUD_SCENE.instantiate()
		hud_socket.add_child(active_hud)
		reticle_passive = active_hud.get_node_or_null("Fighter Reticle passive") as TextureRect
		reticle_active = active_hud.get_node_or_null("Fighter Reticle active") as TextureRect
		reticle_tracking =	active_hud.get_node_or_null("Fighter Reticle tracking") as TextureRect
		speed_progressbar = active_hud.get_node_or_null("Speed ProgressBar") as ProgressBar
		speed_progressbar.max_value = max_speed
		fdai_pivot = active_hud.get_node_or_null("PanelContainer/SubViewportContainer/SubViewport/ballpivot") as Node3D
		
		
func exit_ship() -> void:
	is_occupied = false
	player_ref.visible = true
	player_ref.process_mode = Node.PROCESS_MODE_INHERIT

	# Remove the starfighter HUD when leaving the ship
	if is_instance_valid(active_hud):
		active_hud.queue_free()
		active_hud = null
	reticle_passive = null
	reticle_active = null
	reticle_tracking = null
	speed_progressbar = null
	reticles.clear()
	fdai_pivot = null


	# THE FIX: Tell the ship to look for the player again
	$Area3D.monitoring = false
	$Area3D.monitoring = true
	# Put the player beside the ship
	player_ref.global_position = global_position + (global_transform.basis.x * -3.0)

	var p_cam = player_ref.find_child("Camera3D")
	if p_cam:
		p_cam.make_current()
	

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
		HUD.set_message("🚨Turrets Overheated!🔥")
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
