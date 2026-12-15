class_name Player
extends CharacterBody3D
## Kontroler gracza FPP z dwiema linkami z bioder (prototyp ruchu).
## Origin ciała jest w stopach. Spacja w powietrzu odpala doładowanie gazem.

@export_group("Ground")
@export var walk_speed: float = 6.0
@export var sprint_speed: float = 10.0
@export var crouch_speed: float = 3.0
@export var ground_accel: float = 60.0
@export var jump_velocity: float = 6.5
@export var gravity: float = 22.0

@export_group("Air")
## Sterowanie w locie bez linek (styl „air strafe”).
@export var air_accel: float = 10.0
@export var air_max_wish_speed: float = 8.0
## Sterowanie wahadłem, gdy wisi przynajmniej jedna linka.
@export var air_accel_attached: float = 14.0
@export var air_drag: float = 0.08
@export var max_speed: float = 70.0

@export_group("Gas")
@export var gas_max: float = 100.0
@export var boost_accel: float = 28.0
@export var boost_cost: float = 25.0
## Mnożnik zwijania linek podczas doładowania.
@export var boost_reel_mult: float = 2.5
@export var gas_regen_ground: float = 40.0
@export var gas_regen_air: float = 5.0

@export_group("Camera")
@export var mouse_sensitivity: float = 0.0022
@export var gamepad_look_speed: float = 3.0
@export var base_fov: float = 80.0
@export var max_fov: float = 100.0
@export var fov_min_speed: float = 12.0
@export var fov_max_speed: float = 45.0
@export var max_tilt_deg: float = 4.0

@export_group("Body")
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.1
## Odległość oczu od czubka głowy.
@export var eye_offset: float = 0.2
@export var fall_reset_y: float = -30.0

var gas: float = 0.0
var is_boosting: bool = false

var _pitch: float = 0.0
var _boost_armed: bool = false
var _spawn_transform: Transform3D = Transform3D.IDENTITY

@onready var head: Node3D = %Head
@onready var camera: Camera3D = %Camera
@onready var collision: CollisionShape3D = %Collision
@onready var hook_left: GrappleHook = %HookLeft
@onready var hook_right: GrappleHook = %HookRight
@onready var _capsule: CapsuleShape3D = collision.shape as CapsuleShape3D


func _ready() -> void:
	add_to_group("player")
	gas = gas_max
	camera.fov = base_fov
	hook_left.setup(self, camera)
	hook_right.setup(self, camera)
	set_spawn(global_transform)
	if not Platform.is_mobile:
		_set_mouse_captured(true)
	EventBus.player_spawned.emit(self)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			add_look_input((event as InputEventMouseMotion).relative * mouse_sensitivity)
	elif event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed and not Platform.is_mobile \
				and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_set_mouse_captured(true)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and not Platform.is_mobile:
		_set_mouse_captured(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
	var look: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		add_look_input(look * gamepad_look_speed * delta)

	_update_crouch(delta)
	_update_hook_input(hook_left, &"grapple_left")
	_update_hook_input(hook_right, &"grapple_right")
	for hook: GrappleHook in get_hooks():
		hook.tick(delta)

	var attached: bool = is_any_hook_attached()
	var on_floor: bool = is_on_floor()
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish: Vector3 = global_basis * Vector3(input_dir.x, 0.0, input_dir.y)

	if on_floor and not attached:
		_move_ground(wish, delta)
	else:
		_move_air(wish, attached, delta)

	if not on_floor:
		velocity.y -= gravity * delta
	if on_floor and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	_update_boost(on_floor, delta)
	var reel_mult: float = boost_reel_mult if is_boosting else 1.0
	for hook: GrappleHook in get_hooks():
		velocity = hook.apply_forces(velocity, delta, reel_mult)

	if not on_floor:
		velocity *= 1.0 - air_drag * delta
	velocity = velocity.limit_length(max_speed)

	move_and_slide()
	for hook: GrappleHook in get_hooks():
		var correction: Vector3 = hook.get_correction()
		if correction != Vector3.ZERO:
			move_and_collide(correction)

	_update_camera_effects(delta)
	if global_position.y < fall_reset_y:
		respawn()


func get_hooks() -> Array[GrappleHook]:
	return [hook_left, hook_right]


func is_any_hook_attached() -> bool:
	return hook_left.is_attached() or hook_right.is_attached()


## Obrót kamery w radianach (x = odchylenie, y = pochylenie). Używane przez mysz, pada i dotyk.
func add_look_input(delta_radians: Vector2) -> void:
	rotate_y(-delta_radians.x)
	_pitch = clampf(_pitch - delta_radians.y, deg_to_rad(-89.0), deg_to_rad(89.0))
	head.rotation.x = _pitch


func set_spawn(spawn: Transform3D) -> void:
	_spawn_transform = spawn


func respawn() -> void:
	for hook: GrappleHook in get_hooks():
		hook.release()
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	gas = gas_max


func _update_hook_input(hook: GrappleHook, action: StringName) -> void:
	if Input.is_action_just_pressed(action):
		hook.fire()
	elif Input.is_action_just_released(action):
		hook.release()


func _move_ground(wish: Vector3, delta: float) -> void:
	var target_speed: float = walk_speed
	if Input.is_action_pressed("crouch"):
		target_speed = crouch_speed
	elif Input.is_action_pressed("sprint"):
		target_speed = sprint_speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(wish * target_speed, ground_accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _move_air(wish: Vector3, attached: bool, delta: float) -> void:
	if wish == Vector3.ZERO:
		return
	if attached:
		velocity += wish * air_accel_attached * delta
		return
	var current: float = velocity.dot(wish)
	var add: float = air_max_wish_speed - current
	if add > 0.0:
		velocity += wish * minf(air_accel * delta, add)


func _update_boost(on_floor: bool, delta: float) -> void:
	if Input.is_action_just_pressed("jump") and not on_floor:
		_boost_armed = true
	if not Input.is_action_pressed("jump"):
		_boost_armed = false
	is_boosting = _boost_armed and gas > 0.0
	if is_boosting:
		var forward: Vector3 = -camera.global_basis.z
		velocity += forward * boost_accel * delta
		gas = maxf(0.0, gas - boost_cost * delta)
	elif on_floor:
		gas = minf(gas_max, gas + gas_regen_ground * delta)
	else:
		gas = minf(gas_max, gas + gas_regen_air * delta)


func _update_crouch(delta: float) -> void:
	var target: float = crouch_height if Input.is_action_pressed("crouch") else stand_height
	_capsule.height = move_toward(_capsule.height, target, 6.0 * delta)
	collision.position.y = _capsule.height * 0.5
	head.position.y = _capsule.height - eye_offset


func _update_camera_effects(delta: float) -> void:
	var t: float = clampf((velocity.length() - fov_min_speed) / (fov_max_speed - fov_min_speed), 0.0, 1.0)
	var blend: float = 1.0 - exp(-6.0 * delta)
	camera.fov = lerpf(camera.fov, lerpf(base_fov, max_fov, t), blend)
	var lateral: float = velocity.dot(global_basis.x)
	var tilt: float = -clampf(lateral / 30.0, -1.0, 1.0) * deg_to_rad(max_tilt_deg)
	camera.rotation.z = lerpf(camera.rotation.z, tilt, blend)


func _set_mouse_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
