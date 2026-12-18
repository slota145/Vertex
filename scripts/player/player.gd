class_name Player
extends CharacterBody3D
## Kontroler gracza FPP z dwiema linkami z bioder (prototyp ruchu).
## Origin ciała jest w stopach. Spacja w powietrzu odpala doładowanie gazem.
## Trzyma bronie (aktywna jest jedna) i zdrowie (`%Health`). Wszystkie bronie wiszą pod kamerą (`%Rifle`,
## `%Shotgun`, `%Dmr`, `%Sniper`, `%Battle`, `%Pistol`, `%Katana`), ale noszone są 4: 2 główne z zestawu
## (`Inventory.loadout`, klawisze 1 i 3), katana (2) i pistolet (4) — `get_weapons()`.
## Odpowiada za odrzut, wstrząsy kamery i doskok przy cięciu.
## Z linką zaczepioną wyżej na ścianie i „do przodu” gracz wbiega pionowo po ścianie.
## Perki mobilności progu II: Proca (puszczenie linki, gdy bujanie wynosi w górę), Podwójne linki
## (`GrappleHook.instant_refire`), Parkour (krótki bieg po ścianie bez linki) i Uderzenie z powietrza.

## Gracz dostał obrażenia; `amount` = część, która przeszła na zdrowie (po bloku i tarczy),
## `from` to pozycja źródła (dla wskaźnika kierunku w HUD).
signal damaged(amount: float, from: Vector3)
signal weapon_switched(weapon: Weapon)
## Proca: puszczenie linki w dobrym momencie dało doładowanie.
signal slingshot_fired()
## Uderzenie z powietrza wylądowało: wysokość spadku i liczba trafionych wrogów.
signal ground_pounded(height: float, hits: int)
## Martwe oko włączone/wyłączone.
signal dead_eye_changed(active: bool)

## Martwe oko: ile sekund działa na ziemi (wg poziomu perku; poz. 1 tylko w locie).
## Jetpack: mnożnik zużycia gazu na poziom perku.
const JETPACK_GAS_MULT: Array[float] = [1.0, 1.0, 0.85, 0.7]
const DEAD_EYE_GROUND_TIME: Array[float] = [0.0, 0.0, 1.5, 3.0]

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
## Szybki lot: WASD obraca tor lotu w poziomie bez utraty prędkości (rad/s przy pełnym wychyleniu).
@export var air_steer_rate: float = 1.8
## Szybki lot: „do tyłu” względem kierunku lotu hamuje (m/s²).
@export var air_brake: float = 6.0
## Sterowanie wahadłem, gdy wisi przynajmniej jedna linka.
@export var air_accel_attached: float = 22.0
@export var air_drag: float = 0.08
@export var max_speed: float = 70.0

@export_group("Gas")
@export var gas_max: float = 100.0
@export var boost_accel: float = 28.0
@export var boost_cost: float = 25.0
## Mnożnik zwijania linek podczas doładowania.
@export var boost_reel_mult: float = 2.5
## Gaz przy zaczepionej lince: lot po prostej do kotwicy z tą prędkością (m/s).
@export var zip_speed: float = 40.0
## Jak szybko prędkość dochodzi do toru lotu po prostej (m/s²).
@export var zip_accel: float = 140.0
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
## Maksymalny kąt wstrząsu kamery przy pełnej traumie (stopnie).
@export var max_shake_deg: float = 2.5
@export var trauma_decay: float = 1.8
## Szybkość powrotu celownika po odrzucie.
@export var recoil_return_speed: float = 9.0

@export_group("Mantle")
## Maks. wysokość krawędzi nad stopami, gdy wisimy na lince blisko niej.
@export var mantle_hook_reach: float = 5.0
## Maks. wysokość krawędzi bez linki (w powietrzu, „do przodu” przy ścianie).
@export var mantle_reach: float = 2.0
## Kotwica linki musi być tak blisko bioder, żeby linka mogła nas podciągnąć.
@export var mantle_anchor_distance: float = 4.5
@export var mantle_duration: float = 0.38
## Prędkość do przodu po wejściu na krawędź.
@export var mantle_exit_speed: float = 4.0

@export_group("Wall run")
## Prędkość biegu w górę po ścianie z linką (sprint = szybciej).
@export var wall_run_speed: float = 9.0
@export var wall_run_sprint_speed: float = 12.0
@export var wall_run_strafe_speed: float = 3.0
## Jak daleko od powierzchni kapsuły może być ściana, żeby zacząć bieg.
@export var wall_run_reach: float = 0.9
@export var wall_jump_push: float = 9.0
@export var wall_jump_up: float = 6.0
@export var wall_step_interval: float = 0.24

@export_group("Body")
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.1
## Odległość oczu od czubka głowy.
@export var eye_offset: float = 0.2
## Upadek poniżej tej wysokości (pod miasto) zabija; łup zostaje w `get_safe_position()`.
@export var fall_death_y: float = -30.0

@export_group("Skill moves")
## Dash gazem (perk `mob_gas_dash`): drugie wciśnięcie gazu w tym czasie = zryw; koszt gazu i odnowienie.
@export var dash_window: float = 0.3
@export var dash_gas_cost: float = 30.0
@export var dash_cooldown: float = 0.8
## Wślizg (perk `mob_slide`): kucanie przy tej prędkości poziomej (w biegu albo przy lądowaniu).
@export var slide_min_speed: float = 7.5
## Hamowanie ślizgu (m/s²), premia prędkości na starcie i skręcanie toru (rad/s).
@export var slide_friction: float = 3.0
@export var slide_boost: float = 1.5
@export var slide_steer: float = 1.2
## Proca (perk `mob_slingshot`): puszczenie linki w locie, gdy bujanie wynosi w górę po drugiej stronie kotwicy —
## najmniejszy kąt linki od pionu (st.), prędkość pozioma i pionowa; wybicie w górę i odnowienie.
@export var slingshot_min_angle_deg: float = 25.0
@export var slingshot_min_speed: float = 6.0
@export var slingshot_min_vertical: float = -2.0
@export var slingshot_lift: float = 4.0
@export var slingshot_cooldown: float = 0.8
## Parkour (perk `mob_parkour`, raz na lot): bieg w górę ściany przed sobą albo wzdłuż ściany obok
## (od tej prędkości poziomej), z łukiem w górę na początku biegu w bok.
@export var parkour_up_speed: float = 8.0
@export var parkour_side_min_speed: float = 7.0
@export var parkour_side_lift: float = 2.5
## Uderzenie z powietrza (perk `mob_ground_pound`): min. wysokość nad ziemią, prędkość pikowania,
## obrażenia za metr spadku (z granicami), odrzut, wybicie i oszołomienie trafionych.
@export var pound_min_height: float = 2.5
@export var pound_dive_speed: float = 34.0
@export var pound_damage_per_m: float = 2.5
@export var pound_min_damage: float = 15.0
@export var pound_max_damage: float = 80.0
@export var pound_force: float = 12.0
@export var pound_lift: float = 5.0
@export var pound_stun: float = 1.0
## Martwe oko (perk `gun_dead_eye`): celowanie z broni palnej w locie zwalnia świat do wartości perku;
## gaz na sekundę czasu rzeczywistego i czas przejścia (s).
@export var dead_eye_gas_drain: float = 14.0
@export var dead_eye_blend: float = 0.15
## Ile gazu trzeba, żeby spowolnienie wystartowało (po wyczerpaniu nie miga przy odnowie gazu w locie).
@export var dead_eye_min_gas: float = 10.0
## Zakrzywienie grawitacji (psionika `psi_gravity_walk`): ściana działa jak podłoga — prędkość chodu
## (sprint), przechył kamery i wybicie z krawędzi na dach.
@export var wall_walk_speed: float = 7.0
@export var wall_walk_sprint_speed: float = 10.0
@export var wall_walk_tilt_deg: float = 10.0
@export var wall_walk_top_pop: float = 6.0
## Jetpack (perk `mob_jetpack`): gaz w powietrzu bez linek = ciąg w górę (m/s², z grawitacją netto ok. +12)
## i sterowanie w poziomie klawiszami ruchu; najwyższa prędkość wznoszenia (× wartość perku).
@export var jetpack_lift: float = 34.0
@export var jetpack_steer: float = 22.0
@export var jetpack_max_rise: float = 10.0

var gas: float = 0.0
var is_boosting: bool = false
## Gaz działa teraz jako jetpack (perk `mob_jetpack`, bez linek).
var is_jetpacking: bool = false

var _pitch: float = 0.0
var _boost_armed: bool = false
var _spawn_transform: Transform3D = Transform3D.IDENTITY
## Ostatnia pozycja na podłodze (skrzynka z łupem po śmierci).
var _safe_position: Vector3 = Vector3.ZERO
var _trauma: float = 0.0
var _tilt: float = 0.0
var _shake_time: float = 0.0
## Część odrzutu, która jeszcze ma wrócić (radiany: x = odchylenie, y = pochylenie).
var _recoil_pending: Vector2 = Vector2.ZERO
var _look_delta: Vector2 = Vector2.ZERO
var current_weapon: Weapon
## Noszone bronie z ostatniej zmiany zestawu (do podmiany aktywnej broni).
var _carried: Array[Weapon] = []
var _lunge_time: float = 0.0
var _lunge_velocity: Vector3 = Vector3.ZERO
var _mantling: bool = false
var _mantle_t: float = 0.0
var _mantle_from: Vector3 = Vector3.ZERO
var _mantle_to: Vector3 = Vector3.ZERO
var _mantle_dir: Vector3 = Vector3.ZERO
var _wall_running: bool = false
var _wall_normal: Vector3 = Vector3.ZERO
var _wall_run_cooldown: float = 0.0
var _step_timer: float = 0.0
var _base_gas_max: float = 0.0
var _base_max_health: float = 0.0
var _pendulum: bool = false
var _clock: float = 0.0
var _last_gas_tap: float = -10.0
var _dash_cooldown: float = 0.0
var _slide_left: float = 0.0
var _was_on_floor: bool = true
var _base_hook_range: float = 0.0
var _slingshot_cooldown: float = 0.0
var _parkour_left: float = 0.0
var _parkour_used: bool = false
var _parkour_side: bool = false
var _parkour_normal: Vector3 = Vector3.ZERO
var _parkour_along: Vector3 = Vector3.ZERO
var _parkour_speed: float = 0.0
var _pounding: bool = false
var _pound_start_y: float = 0.0
## Stan przycisków w poprzedniej klatce (zbocza także dla dotyku i testów, które wciskają poza klatką fizyki).
var _crouch_was_pressed: bool = false
var _hook_was_pressed: Dictionary = {}
var _dead_eye: bool = false
var _dead_eye_scale: float = 1.0
var _dead_eye_ground_left: float = 0.0
var _wall_walking: bool = false
var _jet_spark: float = 0.0
var _walk_normal: Vector3 = Vector3.ZERO

@onready var head: Node3D = %Head
@onready var camera: Camera3D = %Camera
@onready var collision: CollisionShape3D = %Collision
@onready var hook_left: GrappleHook = %HookLeft
@onready var hook_right: GrappleHook = %HookRight
@onready var rifle: HitscanWeapon = %Rifle
@onready var katana: MeleeWeapon = %Katana
@onready var shotgun: HitscanWeapon = %Shotgun
@onready var pistol: HitscanWeapon = %Pistol
@onready var dmr: HitscanWeapon = %Dmr
@onready var battle: HitscanWeapon = %Battle
@onready var sniper: HitscanWeapon = %Sniper
## Tarcza energetyczna (tworzona w `_ready`), pochłania część obrażeń przed zdrowiem.
var shield: EnergyShield
## Psi-energia i aktywne zdolności psioniki (tworzone w `_ready`).
var psi: PsiAbilities
## Hak w wroga (perki progu III mobilności): przyciąganie, abordaż, jazda na maszynie.
var hook_combat: HookCombat
var ultimate: Ultimate
@onready var health: HealthComponent = %Health
@onready var _capsule: CapsuleShape3D = collision.shape as CapsuleShape3D


func _ready() -> void:
	add_to_group("player")
	_safe_position = global_position
	_base_gas_max = gas_max
	_base_max_health = health.max_health
	shield = EnergyShield.new()
	shield.name = "Shield"
	add_child(shield)
	psi = PsiAbilities.new()
	psi.name = "Psi"
	add_child(psi)
	psi.setup(self)
	_base_hook_range = hook_left.max_range
	_apply_upgrades()
	gas = gas_max
	camera.fov = base_fov
	hook_left.setup(self, camera)
	hook_right.setup(self, camera)
	hook_combat = HookCombat.new()
	hook_combat.name = "HookCombat"
	add_child(hook_combat)
	hook_combat.setup(self)
	ultimate = Ultimate.new()
	ultimate.name = "Ultimate"
	add_child(ultimate)
	ultimate.setup(self)
	for weapon: Weapon in get_all_weapons():
		weapon.setup(self, camera)
		weapon.unequip()
	_carried = get_weapons()
	current_weapon = _carried[0]
	current_weapon.equip()
	_apply_all_mods()
	Inventory.equipped_changed.connect(_on_equipped_changed)
	Inventory.loadout_changed.connect(_on_loadout_changed)
	health.died.connect(_on_died)
	Inventory.shop_changed.connect(_apply_upgrades)
	Inventory.skills_changed.connect(_apply_skills)
	_apply_skills()
	set_spawn(global_transform)
	if not Platform.is_mobile:
		_set_mouse_captured(true)
	EventBus.player_spawned.emit(self)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			add_look_input((event as InputEventMouseMotion).relative * mouse_sensitivity * _sensitivity_mult())
	elif event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed and not Platform.is_mobile \
				and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_set_mouse_captured(true)
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	ultimate.tick(delta)
	# Spowolnienie czasu (ultimate): świat zwalnia, gracz żyje w tempie rzeczywistym.
	var time_mult: float = ultimate.get_player_time_mult()
	delta *= time_mult
	if DevCheats.infinite_gas:
		gas = gas_max
	var look: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		add_look_input(look * gamepad_look_speed * _sensitivity_mult() * delta)
	_update_weapon_switch()
	if Input.is_action_just_pressed("use_medkit"):
		use_medkit()
	if Input.is_action_just_pressed("use_gas_can"):
		use_gas_can()
	_clock += delta
	psi.tick(delta)
	if not ultimate.blocks_weapon():
		current_weapon.tick(delta)
	_update_recoil(delta)
	_update_dead_eye(delta)
	if ultimate.controls_player():
		velocity = Vector3.ZERO
		_update_camera_effects(delta)
		return
	if _mantling:
		_update_mantle(delta)
		_update_camera_effects(delta)
		return

	_update_crouch(delta)
	_slingshot_cooldown = maxf(0.0, _slingshot_cooldown - delta)
	_update_hook_input(hook_left, &"grapple_left")
	_update_hook_input(hook_right, &"grapple_right")
	for hook: GrappleHook in get_hooks():
		hook.tick(delta)
	hook_combat.tick(delta)

	var attached: bool = is_any_hook_attached()
	var on_floor: bool = is_on_floor()
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish: Vector3 = global_basis * Vector3(input_dir.x, 0.0, input_dir.y)

	# Wahadło: kucanie z zaczepioną linką w powietrzu trzyma jej długość (czyste bujanie).
	_pendulum = attached and not on_floor and Input.is_action_pressed("crouch")
	for hook: GrappleHook in get_hooks():
		hook.held = _pendulum

	var wall_handled: bool = _lunge_time <= 0.0 and _update_wall_walk(input_dir, attached, delta)
	if not wall_handled and _lunge_time <= 0.0:
		wall_handled = _update_wall_run(input_dir, delta)
	if not wall_handled and _lunge_time <= 0.0:
		wall_handled = _update_parkour(input_dir, on_floor, attached, delta)
	_update_ground_pound(on_floor, attached)
	if _lunge_time > 0.0:
		_lunge_time -= delta
		velocity = _lunge_velocity
		if _lunge_time <= 0.0:
			velocity *= 0.35
	elif wall_handled:
		pass
	elif on_floor and not attached:
		if not _update_slide(wish, delta):
			_move_ground(wish, delta)
	else:
		_move_air(wish, attached, delta)

	var zipping: bool = attached and not _wall_running and _lunge_time <= 0.0 and _wants_boost(on_floor)
	if not on_floor and _lunge_time <= 0.0 and not _wall_running and not zipping:
		velocity.y -= gravity * delta
	if _pounding:
		velocity.y = minf(velocity.y, -pound_dive_speed)
	if on_floor and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
	_update_dash(on_floor, wish, delta)

	_update_boost(on_floor, delta, zipping)
	zipping = zipping and is_boosting
	if zipping:
		_update_zip(delta)
	var reel_mult: float = boost_reel_mult if is_boosting else 1.0
	for hook: GrappleHook in get_hooks():
		if _wall_running or zipping:
			hook.snap_rope()
		else:
			velocity = hook.apply_forces(velocity, delta, reel_mult)

	if not on_floor:
		velocity *= 1.0 - air_drag * delta
	velocity = velocity.limit_length(max_speed)

	velocity *= time_mult
	move_and_slide()
	velocity /= time_mult
	for hook: GrappleHook in get_hooks():
		var correction: Vector3 = hook.get_correction()
		if correction != Vector3.ZERO:
			move_and_collide(correction)

	_was_on_floor = is_on_floor()
	if _pounding and is_on_floor():
		_pound_impact()
	if not is_on_floor():
		_try_mantle(input_dir)
	elif not _mantling:
		_safe_position = global_position
	_update_camera_effects(delta)
	if global_position.y < fall_death_y and health.is_alive():
		if DevCheats.god_mode:
			teleport_to(Transform3D(global_basis, _safe_position + Vector3.UP * 0.5))
		else:
			health.kill()


func get_hooks() -> Array[GrappleHook]:
	return [hook_left, hook_right]


func is_any_hook_attached() -> bool:
	return hook_left.is_attached() or hook_right.is_attached()


## Czy linki są w trybie wahadła (stała długość).
func is_pendulum() -> bool:
	return _pendulum


## Czy kapsuła jest obniżona (kucanie albo brak miejsca, żeby wstać).
func is_crouching() -> bool:
	return _capsule.height < stand_height - 0.05


## Wślizg (perk `mob_slide`).
func is_sliding() -> bool:
	return _slide_left > 0.0


func is_mantling() -> bool:
	return _mantling


func is_wall_running() -> bool:
	return _wall_running


## Zakrzywienie grawitacji: gracz chodzi po ścianie (normalna ściany w `get_wall_walk_normal()`).
func is_wall_walking() -> bool:
	return _wall_walking


func get_wall_walk_normal() -> Vector3:
	return _walk_normal if _wall_walking else Vector3.ZERO


## Martwe oko: spowolnienie czasu w toku.
func is_dead_eye() -> bool:
	return _dead_eye


## Siła spowolnienia Martwego oka 0..1 (HUD).
func get_dead_eye_strength() -> float:
	var target: float = Inventory.get_skill_value(&"gun_dead_eye")
	if target <= 0.0 or target >= 1.0:
		return 0.0
	return clampf((1.0 - _dead_eye_scale) / (1.0 - target), 0.0, 1.0)


## Parkour: bieg po ścianie bez linki (perk `mob_parkour`).
func is_parkouring() -> bool:
	return _parkour_left > 0.0


## Uderzenie z powietrza: pikowanie w toku.
func is_pounding() -> bool:
	return _pounding


## Proca: czy puszczenie zaczepionej linki teraz da doładowanie (HUD pokazuje napis).
func is_slingshot_ready() -> bool:
	if Inventory.get_skill_level(&"mob_slingshot") <= 0 or _slingshot_cooldown > 0.0 or is_on_floor() \
			or _wall_running:
		return false
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if horizontal.length() < slingshot_min_speed or velocity.y < slingshot_min_vertical:
		return false
	for hook: GrappleHook in get_hooks():
		if not hook.is_attached():
			continue
		var from_anchor: Vector3 = hook.get_hip_position() - hook.anchor
		# Po drugiej stronie kotwicy, oddalając się od pionu (bujanie wynosi w górę).
		if rad_to_deg(from_anchor.angle_to(Vector3.DOWN)) >= slingshot_min_angle_deg \
				and Vector3(from_anchor.x, 0.0, from_anchor.z).dot(horizontal) > 0.0:
			return true
	return false


## Obrót kamery w radianach (x = odchylenie, y = pochylenie). Używane przez mysz, pada i dotyk.
func add_look_input(delta_radians: Vector2) -> void:
	_look_delta += delta_radians
	_rotate_view(delta_radians)


func get_pitch() -> float:
	return _pitch


## Czy kapsuła gracza zmieści się ze stopami w `feet` (świat i wrogowie).
func fits_at(feet: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision.shape
	query.transform = Transform3D(collision.global_basis,
			feet + Vector3.UP * 0.05 + (collision.global_position - global_position))
	query.collision_mask = 1 | 4
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Ustawia kierunek patrzenia wprost (radiany). Kasuje zaległy powrót odrzutu.
func set_view_angles(yaw: float, pitch: float) -> void:
	rotation.y = yaw
	_pitch = clampf(pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	head.rotation.x = _pitch
	_recoil_pending = Vector2.ZERO


## Ruch kamery od ostatniego wywołania (dla bujania broni).
func consume_look_delta() -> Vector2:
	var result: Vector2 = _look_delta
	_look_delta = Vector2.ZERO
	return result


## Podbicie celownika po strzale (stopnie). `recovery` = jaka część wraca sama.
func apply_recoil(pitch_deg: float, yaw_deg: float, recovery: float) -> void:
	var kick := Vector2(deg_to_rad(yaw_deg), -deg_to_rad(pitch_deg))
	_rotate_view(kick)
	_recoil_pending -= kick * recovery


## Wstrząs kamery: trauma 0..1, efekt rośnie z kwadratem.
func add_trauma(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


## Noszone bronie w kolejności klawiszy 1–4: główna 1, katana, główna 2, pistolet.
func get_weapons() -> Array[Weapon]:
	return [get_primary(0), katana, get_primary(1), pistol]


## Wszystkie bronie gracza (także te, które zostały w bazie): moduły, sygnały trafień.
func get_all_weapons() -> Array[Weapon]:
	return [rifle, katana, shotgun, pistol, dmr, sniper, battle]


## Broń główna w slocie zestawu (0 = klawisz 1, 1 = klawisz 3), wg `Inventory.loadout`.
func get_primary(slot: int) -> HitscanWeapon:
	match Inventory.get_primary(slot):
		&"shotgun":
			return shotgun
		&"dmr":
			return dmr
		&"battle":
			return battle
		&"sniper":
			return sniper
	return rifle


## Broń palna do HUD: aktywna, a przy katanie — pierwsza broń główna.
func get_firearm() -> HitscanWeapon:
	var firearm := current_weapon as HitscanWeapon
	return firearm if firearm != null else get_primary(0)


func switch_weapon(index: int) -> void:
	var weapons: Array[Weapon] = get_weapons()
	var next: Weapon = weapons[posmod(index, weapons.size())]
	if next == current_weapon:
		return
	current_weapon.unequip()
	current_weapon = next
	current_weapon.equip()
	Fx.play_sound(Fx.WEAPON_SWITCH, -6.0, 0.05)
	weapon_switched.emit(current_weapon)


func is_lunging() -> bool:
	return _lunge_time > 0.0


## Doskok (np. cięcie katany do wroga): stała prędkość przez `duration` sekund.
func apply_lunge(lunge_velocity: Vector3, duration: float, max_time: float = 0.4) -> void:
	_lunge_velocity = lunge_velocity
	_lunge_time = clampf(duration, 0.05, max_time)
	for hook: GrappleHook in get_hooks():
		hook.release()


## Zmiana kierunku trwającego doskoku (abordaż goni ruchomy cel).
func set_lunge_velocity(lunge_velocity: Vector3) -> void:
	_lunge_velocity = lunge_velocity


## Koniec doskoku w następnej klatce (dolot do celu przed czasem).
func end_lunge() -> void:
	if _lunge_time > 0.0:
		_lunge_time = minf(_lunge_time, 0.0001)


func take_damage(amount: float, from: Vector3, source: Node3D = null) -> void:
	if not health.is_alive() or ultimate.is_invulnerable() or DevCheats.god_mode:
		return
	var original: float = amount
	amount = current_weapon.filter_damage(amount, from, source)
	if amount <= 0.0:
		return
	var to_health: float = shield.absorb(amount)
	health.take_damage(to_health, from)
	add_trauma(0.25 * (amount * 0.4 + to_health * 0.6) / original)
	if to_health > amount * 0.5:
		Fx.play_sound(Fx.PLAYER_HURT, -4.0, 0.1)
	damaged.emit(to_health, from)


## Apteczka z ekwipunku: leczy, jeśli gracz jest ranny. Zwraca, czy użyto.
func use_medkit() -> bool:
	if not health.is_alive() or health.health >= health.max_health:
		return false
	if not Inventory.use_medkit():
		return false
	health.heal(Inventory.get_shop().medkit_heal)
	Fx.play_sound(Fx.MEDKIT_USE, -4.0, 0.05)
	return true


## Kanister gazu z ekwipunku: od razu napełnia zbiornik. Zwraca, czy użyto.
func use_gas_can() -> bool:
	if gas >= gas_max - 0.5:
		return false
	if not Inventory.use_gas_can():
		return false
	gas = gas_max
	Fx.play_sound(Fx.GAS_REFILL, -4.0, 0.05)
	return true


func set_spawn(spawn: Transform3D) -> void:
	_spawn_transform = spawn


## Gdzie się odrodzić: baza albo najbliższa (od miejsca śmierci) otwarta kryjówka ruchu oporu.
func get_respawn_transform() -> Transform3D:
	var best: Transform3D = _spawn_transform
	var best_dist: float = _safe_position.distance_to(_spawn_transform.origin)
	for safehouse: Safehouse in Safehouse.find_all(get_tree()):
		if not safehouse.is_unlocked():
			continue
		var dist: float = _safe_position.distance_to(safehouse.spawn_point)
		if dist < best_dist:
			best_dist = dist
			best = safehouse.get_spawn_transform()
	return best


## Ostatnie miejsce, w którym gracz stał na podłodze (tu zostaje łup po śmierci).
func get_safe_position() -> Vector3:
	return _safe_position


func respawn() -> void:
	for hook: GrappleHook in get_hooks():
		hook.release()
	var spawn: Transform3D = get_respawn_transform()
	global_transform = spawn
	_safe_position = spawn.origin
	velocity = Vector3.ZERO
	gas = gas_max
	_mantling = false
	_wall_running = false
	_wall_walking = false
	_lunge_time = 0.0
	_slide_left = 0.0
	_pounding = false
	_parkour_left = 0.0
	_reset_dead_eye()
	ultimate.reset()
	hook_combat.reset()
	health.reset()
	shield.reset()
	psi.reset()
	_trauma = 0.0
	_recoil_pending = Vector2.ZERO


# --- Dev / cheats (panel trybu deweloperskiego) ----------------------------------

## Punkt odrodzenia w bazie oporu (bez kryjówek).
func get_base_spawn() -> Transform3D:
	return _spawn_transform


## Przenosi gracza w miejsce `target`: puszcza linki, zeruje prędkość i ruchy specjalne (bez leczenia).
func teleport_to(target: Transform3D) -> void:
	for hook: GrappleHook in get_hooks():
		hook.release()
	global_transform = target
	_safe_position = target.origin
	velocity = Vector3.ZERO
	_mantling = false
	_wall_running = false
	_wall_walking = false
	_lunge_time = 0.0
	_slide_left = 0.0
	_pounding = false
	_parkour_left = 0.0


## Pełne zdrowie, tarcza i gaz (tylko żywy gracz).
func restore_full() -> void:
	if not health.is_alive():
		return
	health.heal(health.max_health)
	shield.restore(shield.data.capacity)
	gas = gas_max


## Sprawdza, czy można wejść na krawędź: przy lince blisko kotwicy albo przy ścianie z wciśniętym „do przodu”.
func _try_mantle(input_dir: Vector2) -> void:
	for hook: GrappleHook in get_hooks():
		if hook.is_attached() and hook.get_hip_position().distance_to(hook.anchor) <= mantle_anchor_distance:
			var to_anchor := Vector3(hook.anchor.x - global_position.x, 0.0, hook.anchor.z - global_position.z)
			if to_anchor.length() > 0.05 and _start_mantle_if_ledge(to_anchor.normalized(), mantle_hook_reach):
				return
	if is_on_wall() and input_dir.y < -0.5:
		var normal: Vector3 = get_wall_normal()
		var into_wall := Vector3(-normal.x, 0.0, -normal.z)
		if into_wall.length() > 0.5:
			_start_mantle_if_ledge(into_wall.normalized(), mantle_reach)


func _start_mantle_if_ledge(dir: Vector3, reach: float) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var feet: Vector3 = global_position
	# Najpierw szukamy ściany przed sobą, żeby sondować tuż za jej licem (gracz może wisieć dalej od niej).
	var wall_query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.9,
			feet + Vector3.UP * 0.9 + dir * 2.5, 1, [get_rid()])
	var wall_hit: Dictionary = space.intersect_ray(wall_query)
	var target: Vector3 = Vector3.INF
	# Za licem ściany sondujemy głębiej (za attyką), potem płycej (wąska belka, kładka).
	for depth: float in [0.95, 0.6]:
		var probe: Vector3 = feet + dir * (_capsule.radius + depth)
		if not wall_hit.is_empty():
			var wall_point: Vector3 = wall_hit["position"] as Vector3
			probe = Vector3(wall_point.x, feet.y, wall_point.z) + dir * depth
		target = _ledge_target(space, probe, reach)
		if target != Vector3.INF:
			break
	if target == Vector3.INF:
		return false
	for hook: GrappleHook in get_hooks():
		hook.release()
	_pounding = false
	_parkour_left = 0.0
	_mantling = true
	_stop_wall_walk()
	_mantle_t = 0.0
	_mantle_from = feet
	_mantle_to = target
	_mantle_dir = dir
	velocity = Vector3.ZERO
	add_trauma(0.12)
	return true


## Punkt stania na krawędzi nad `probe` albo Vector3.INF (brak półki lub gracz się nie zmieści).
func _ledge_target(space: PhysicsDirectSpaceState3D, probe: Vector3, reach: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(probe + Vector3.UP * (reach + 0.1),
			probe + Vector3.UP * 0.25, 1, [get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		return Vector3.INF
	var top: Vector3 = hit["position"] as Vector3
	var target := Vector3(probe.x, top.y + 0.05, probe.z)
	var shape := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = _capsule.radius
	capsule.height = stand_height
	shape.shape = capsule
	shape.transform = Transform3D(Basis.IDENTITY, target + Vector3.UP * (stand_height * 0.5 + 0.05))
	shape.collision_mask = 1
	if not space.intersect_shape(shape, 1).is_empty():
		return Vector3.INF
	return target


func _update_mantle(delta: float) -> void:
	_mantle_t = minf(1.0, _mantle_t + delta / mantle_duration)
	# Najpierw w górę, potem do przodu nad krawędź.
	var up_t: float = smoothstep(0.0, 0.6, _mantle_t)
	var forward_t: float = smoothstep(0.35, 1.0, _mantle_t)
	var pos := Vector3(lerpf(_mantle_from.x, _mantle_to.x, forward_t),
			lerpf(_mantle_from.y, _mantle_to.y, up_t),
			lerpf(_mantle_from.z, _mantle_to.z, forward_t))
	global_position = pos
	if _mantle_t >= 1.0:
		_mantling = false
		velocity = _mantle_dir * mantle_exit_speed


func _exit_tree() -> void:
	ultimate.reset()
	_reset_dead_eye()


func _on_died() -> void:
	_reset_dead_eye()
	EventBus.player_died.emit()
	respawn()


func _rotate_view(delta_radians: Vector2) -> void:
	rotate_y(-delta_radians.x)
	_pitch = clampf(_pitch - delta_radians.y, deg_to_rad(-89.0), deg_to_rad(89.0))
	head.rotation.x = _pitch


func _apply_all_mods() -> void:
	for weapon: Weapon in get_all_weapons():
		weapon.apply_mods(Inventory.get_equipped_mods(weapon.get_kind()))
	shield.apply_mods(Inventory.get_equipped_mods(EnergyShield.KIND))


func _on_equipped_changed(kind: StringName) -> void:
	if kind == EnergyShield.KIND:
		shield.apply_mods(Inventory.get_equipped_mods(kind))
		return
	for weapon: Weapon in get_all_weapons():
		if weapon.get_kind() == kind:
			weapon.apply_mods(Inventory.get_equipped_mods(kind))


## Nowy zestaw broni: aktywna broń, której już nie nosimy, ustępuje tej z tego samego slotu.
func _on_loadout_changed() -> void:
	var index: int = maxi(0, _carried.find(current_weapon))
	_carried = get_weapons()
	if _carried.has(current_weapon):
		return
	current_weapon.unequip()
	current_weapon = _carried[index]
	current_weapon.equip()
	weapon_switched.emit(current_weapon)


## Stałe ulepszenia od handlarza: większe zdrowie i zbiornik gazu.
func _apply_upgrades() -> void:
	var new_health_max: float = _base_max_health + Inventory.get_stat_bonus(&"max_health")
	var health_delta: float = new_health_max - health.max_health
	health.max_health = new_health_max
	if health.is_alive():
		health.health = clampf(health.health + maxf(health_delta, 0.0), 0.0, new_health_max)
	var new_gas_max: float = _base_gas_max + Inventory.get_stat_bonus(&"gas_max")
	gas = clampf(gas + maxf(new_gas_max - gas_max, 0.0), 0.0, new_gas_max)
	gas_max = new_gas_max


## Perki mobilności, które zmieniają parametry (Dłuższe linki).
func _apply_skills() -> void:
	var rope_mult: float = 1.0 + Inventory.get_skill_value(&"mob_long_rope")
	var double_hooks: float = Inventory.get_skill_value(&"mob_double_hooks")
	for hook: GrappleHook in get_hooks():
		hook.max_range = _base_hook_range * rope_mult
		hook.instant_refire = double_hooks > 0.0
		hook.flight_mult = maxf(1.0, double_hooks)


func _sensitivity_mult() -> float:
	return current_weapon.get_sensitivity_mult()


func _update_weapon_switch() -> void:
	var index: int = get_weapons().find(current_weapon)
	if Input.is_action_just_pressed("weapon_slot_1"):
		switch_weapon(0)
	elif Input.is_action_just_pressed("weapon_slot_2"):
		switch_weapon(1)
	elif Input.is_action_just_pressed("weapon_slot_3"):
		switch_weapon(2)
	elif Input.is_action_just_pressed("weapon_slot_4"):
		switch_weapon(3)
	elif Input.is_action_just_pressed("weapon_next"):
		switch_weapon(index + 1)
	elif Input.is_action_just_pressed("weapon_prev"):
		switch_weapon(index - 1)


func _update_recoil(delta: float) -> void:
	if _recoil_pending.length_squared() < 1e-10:
		return
	var step: Vector2 = _recoil_pending * (1.0 - exp(-recoil_return_speed * delta))
	_recoil_pending -= step
	_rotate_view(step)


func _update_hook_input(hook: GrappleHook, action: StringName) -> void:
	var pressed: bool = Input.is_action_pressed(action)
	var was: bool = _hook_was_pressed.get(action, false) as bool
	_hook_was_pressed[action] = pressed
	if pressed and not was:
		hook.fire()
	elif was and not pressed:
		var sling: bool = hook.is_attached() and is_slingshot_ready()
		hook.release()
		if sling:
			_slingshot()


## Proca: doładowanie w kierunku lotu i w górę po puszczeniu linki w dobrym momencie.
func _slingshot() -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var dir: Vector3 = horizontal.normalized()
	velocity += dir * Inventory.get_skill_value(&"mob_slingshot")
	velocity.y = maxf(velocity.y, 0.0) + slingshot_lift
	_slingshot_cooldown = slingshot_cooldown
	Fx.play_sound(Fx.SLINGSHOT, -2.0, 0.06)
	Fx.sparks(global_position + Vector3.UP * 0.9 - dir * 0.5, -dir, Color(1.0, 0.6, 0.25), 22, 9.0, 0.04, 0.3)
	add_trauma(0.18)
	slingshot_fired.emit()


func _move_ground(wish: Vector3, delta: float) -> void:
	var target_speed: float = walk_speed * current_weapon.get_move_speed_mult()
	if is_crouching():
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
		# Rozbujanie wahadła: tylko składowa prostopadła do linki (nie walczy z nią).
		var rope_dir: Vector3 = _get_rope_direction()
		velocity += (wish - rope_dir * wish.dot(rope_dir)) * air_accel_attached * delta
		return
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = horizontal.length()
	if speed > air_max_wish_speed:
		# Szybki lot: skręcanie toru zamiast dodawania prędkości, „do tyłu” hamuje.
		var strength: float = minf(1.0, wish.length())
		var wish_dir: Vector3 = wish / wish.length()
		if (horizontal / speed).dot(wish_dir) < -0.5:
			horizontal = horizontal.move_toward(Vector3.ZERO, air_brake * strength * delta)
		else:
			var angle: float = (horizontal / speed).signed_angle_to(wish_dir, Vector3.UP)
			var step: float = air_steer_rate * strength * delta
			horizontal = horizontal.rotated(Vector3.UP, clampf(angle, -step, step))
		velocity.x = horizontal.x
		velocity.z = horizontal.z
		return
	var current: float = velocity.dot(wish)
	var add: float = air_max_wish_speed - current
	if add > 0.0:
		velocity += wish * minf(air_accel * delta, add)


## Gaz z zaczepioną linką: lot po prostej do kotwicy (przy dwóch linkach do punktu między nimi),
## bez grawitacji i wahadła. Hamuje tuż przed celem, żeby wejście na krawędź mogło przejąć.
func _update_zip(delta: float) -> void:
	var sum := Vector3.ZERO
	var count: int = 0
	for hook: GrappleHook in get_hooks():
		if hook.is_attached():
			sum += hook.anchor
			count += 1
	if count == 0:
		return
	var hip: Vector3 = global_position + Vector3(0, 0.95, 0)
	var to_target: Vector3 = sum / count - hip
	var dist: float = to_target.length()
	if dist < 0.05:
		return
	var speed: float = minf(zip_speed, dist * 4.0)
	velocity = velocity.move_toward(to_target / dist * speed, zip_accel * delta)


## Średni kierunek od bioder do zaczepionych kotwic.
func _get_rope_direction() -> Vector3:
	var sum := Vector3.ZERO
	for hook: GrappleHook in get_hooks():
		if hook.is_attached():
			sum += (hook.anchor - hook.get_hip_position()).normalized()
	return sum.normalized() if sum != Vector3.ZERO else Vector3.UP


## Bieg pionowo po ścianie: linka zaczepiona wyżej na tej ścianie (albo na dachu za nią) + „do przodu”.
## Zwraca true, gdy ta klatka jest obsłużona (bieg albo odbicie skokiem).
func _update_wall_run(input_dir: Vector2, delta: float) -> bool:
	_wall_run_cooldown = maxf(0.0, _wall_run_cooldown - delta)
	var was_running: bool = _wall_running
	_wall_running = false
	if _wall_run_cooldown > 0.0 or input_dir.y > -0.5:
		return false
	var hook: GrappleHook = null
	for candidate: GrappleHook in get_hooks():
		if candidate.is_attached() and candidate.anchor.y > candidate.get_hip_position().y + 0.6 \
				and (hook == null or candidate.anchor.y > hook.anchor.y):
			hook = candidate
	if hook == null:
		return false
	# Ściana przed graczem (trzyma „do przodu”), a w trakcie biegu ta sama ściana.
	var dir: Vector3 = -_wall_normal if was_running else -global_basis.z
	var chest: Vector3 = global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(chest, chest + dir * (_capsule.radius + wall_run_reach),
			1, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var normal: Vector3 = hit["normal"] as Vector3
	# Ściana pionowa, a kotwica na niej albo za nią (nie na innym budynku przed nami).
	if absf(normal.y) > 0.3 or (hook.anchor - (hit["position"] as Vector3)).dot(normal) > 0.8:
		return false
	_wall_normal = normal
	if Input.is_action_just_pressed("jump"):
		# Odbicie od ściany do tyłu i w górę; linka zostaje, więc to start wahadła.
		_wall_run_cooldown = 0.4
		velocity = normal * wall_jump_push + Vector3.UP * wall_jump_up
		add_trauma(0.1)
		return true
	_wall_running = true
	var speed: float = wall_run_sprint_speed if Input.is_action_pressed("sprint") or input_dir.length() > 0.95 \
			else wall_run_speed
	var right: Vector3 = (-normal).cross(Vector3.UP).normalized()
	# Lekko zbiegaj w bok w stronę kotwicy, żeby linka nie ciągnęła ukosem.
	var drift: float = clampf((hook.anchor - global_position).dot(right) * 1.5, -wall_run_strafe_speed,
			wall_run_strafe_speed)
	var side: float = clampf(input_dir.x * wall_run_strafe_speed + drift, -wall_run_strafe_speed,
			wall_run_strafe_speed)
	velocity = Vector3.UP * speed - normal * 2.0 + right * side
	_step_timer -= delta
	if _step_timer <= 0.0 or not was_running:
		_step_timer = wall_step_interval * wall_run_speed / speed
		Fx.play_sound(Fx.WALL_STEP, -6.0, 0.15)
		add_trauma(0.04)
	return true


## Zakrzywienie grawitacji: z „do przodu” przy ścianie gracz przykleja się do niej i chodzi po niej WASD
## względem widoku (do przodu = kierunek patrzenia rzutowany na ścianę; patrząc w ścianę = w górę).
## Narożniki: wewnętrzny = ściana w kierunku ruchu, zewnętrzny = obejście krawędzi. Górna krawędź wybija na
## dach, skok odbija od ściany, koniec zdolności albo linka = puszczenie. Zwraca true, gdy klatka obsłużona.
func _update_wall_walk(input_dir: Vector2, attached: bool, delta: float) -> bool:
	if not psi.is_gravity_walk() or attached or _pounding:
		_stop_wall_walk()
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var chest: Vector3 = global_position + Vector3.UP * 1.0
	var reach: float = _capsule.radius + wall_run_reach
	if not _wall_walking:
		if input_dir.y > -0.5 or _wall_run_cooldown > 0.0:
			return false
		var start: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(chest,
				chest - global_basis.z * reach, 1, [get_rid()]))
		if start.is_empty() or absf((start["normal"] as Vector3).y) > 0.3:
			return false
		_wall_walking = true
		_walk_normal = start["normal"] as Vector3
		_step_timer = 0.0
		Fx.play_sound(Fx.WALL_STEP, -3.0, 0.1)
		add_trauma(0.08)
	if Input.is_action_just_pressed("jump"):
		var push: Vector3 = _walk_normal
		_stop_wall_walk()
		_wall_run_cooldown = 0.4
		velocity = push * wall_jump_push + Vector3.UP * wall_jump_up
		add_trauma(0.1)
		return true
	if is_on_floor() and input_dir.y > 0.5 and _wall_walk_forward().y > 0.0:
		_stop_wall_walk()
		return false
	var normal: Vector3 = _walk_normal
	var forward: Vector3 = _wall_walk_forward()
	var right: Vector3 = forward.cross(normal).normalized()
	var move: Vector3 = forward * -input_dir.y + right * input_dir.x
	var speed: float = wall_walk_sprint_speed if Input.is_action_pressed("sprint") else wall_walk_speed
	# Narożnik wewnętrzny: ściana w kierunku ruchu po ziemi przejmuje rolę „podłogi”.
	var flat := Vector3(move.x, 0.0, move.z)
	if flat.length_squared() > 0.01:
		var ahead: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(chest,
				chest + flat.normalized() * reach, 1, [get_rid()]))
		if not ahead.is_empty():
			var ahead_normal: Vector3 = ahead["normal"] as Vector3
			if absf(ahead_normal.y) < 0.3 and ahead_normal.dot(normal) < 0.7:
				_walk_normal = ahead_normal
				normal = ahead_normal
	var under: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest - normal * reach, 1,
			[get_rid()]))
	if under.is_empty() or absf((under["normal"] as Vector3).y) > 0.3:
		if not _wall_walk_around_corner(space, chest, normal, flat, reach):
			_stop_wall_walk()
			if move.y > 0.0:
				# Ściana się skończyła u góry: wybicie nad krawędź (dalej łapie mantle albo dach).
				velocity = Vector3.UP * wall_walk_top_pop - normal * 3.0
				return true
			return false
		normal = _walk_normal
	else:
		_walk_normal = under["normal"] as Vector3
		normal = _walk_normal
	_wall_running = true
	velocity = move.limit_length(1.0) * speed - normal * 2.0
	if move.length_squared() > 0.04:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = wall_step_interval * wall_walk_speed / speed
			Fx.play_sound(Fx.WALL_STEP, -8.0, 0.15)
	return true


## Kierunek „do przodu” na ścianie: widok rzutowany na płaszczyznę ściany, patrząc prosto w nią — w górę.
func _wall_walk_forward() -> Vector3:
	var view: Vector3 = -camera.global_basis.z
	var projected: Vector3 = view - _walk_normal * view.dot(_walk_normal)
	var lift: float = maxf(0.0, 0.5 - projected.length()) * 2.0
	var forward: Vector3 = projected + Vector3.UP * lift
	return forward.normalized() if forward.length_squared() > 0.0001 else Vector3.UP


## Narożnik zewnętrzny: ściana skończyła się w bok — szukamy lica za krawędzią i przestawiamy gracza na nie.
func _wall_walk_around_corner(space: PhysicsDirectSpaceState3D, chest: Vector3, normal: Vector3, flat: Vector3,
		reach: float) -> bool:
	if flat.length_squared() < 0.01:
		return false
	var dir: Vector3 = flat.normalized()
	var behind: Vector3 = chest - normal * reach
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(behind, behind - dir * reach * 1.5,
			1, [get_rid()]))
	if hit.is_empty():
		return false
	var new_normal: Vector3 = hit["normal"] as Vector3
	if absf(new_normal.y) > 0.3 or new_normal.dot(normal) > 0.7:
		return false
	var point: Vector3 = (hit["position"] as Vector3) + new_normal * (_capsule.radius + 0.08)
	global_position = Vector3(point.x, global_position.y, point.z)
	_walk_normal = new_normal
	return true


func _stop_wall_walk() -> void:
	if _wall_walking:
		_wall_running = false
	_wall_walking = false


## Parkour (raz na lot bez linki, z „do przodu”): bieg w górę ściany przed graczem albo wzdłuż ściany obok
## w szybkim locie. Skok = odbicie od ściany. Zwraca true, gdy ta klatka jest obsłużona.
func _update_parkour(input_dir: Vector2, on_floor: bool, attached: bool, delta: float) -> bool:
	if on_floor or attached:
		_parkour_used = false
		_parkour_left = 0.0
		return false
	var duration: float = Inventory.get_skill_value(&"mob_parkour")
	if duration <= 0.0 or input_dir.y > -0.5 or _pounding:
		_parkour_left = 0.0
		return false
	if _parkour_left <= 0.0:
		if _parkour_used or _wall_run_cooldown > 0.0 or not _start_parkour():
			return false
		_parkour_left = duration
		_parkour_used = true
		add_trauma(0.08)
	# Ściana musi dalej być obok.
	var chest: Vector3 = global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(chest,
			chest - _parkour_normal * (_capsule.radius + wall_run_reach), 1, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.3:
		_parkour_left = 0.0
		return false
	var normal: Vector3 = hit["normal"] as Vector3
	_parkour_normal = normal
	if Input.is_action_just_pressed("jump"):
		_parkour_left = 0.0
		_wall_run_cooldown = 0.4
		velocity = normal * wall_jump_push + Vector3.UP * wall_jump_up
		add_trauma(0.1)
		return true
	_parkour_left -= delta
	_wall_running = true
	if _parkour_side:
		var along: Vector3 = (_parkour_along - normal * _parkour_along.dot(normal)).normalized()
		var t: float = 1.0 - clampf(_parkour_left / duration, 0.0, 1.0)
		velocity = along * _parkour_speed + Vector3.UP * lerpf(parkour_side_lift, -parkour_side_lift, t) - normal * 1.0
	else:
		velocity = Vector3.UP * parkour_up_speed - normal * 2.0
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = wall_step_interval
		Fx.play_sound(Fx.WALL_STEP, -6.0, 0.15)
		add_trauma(0.04)
	return true


## Ściana przed graczem (bieg w górę) albo obok przy szybkim locie wzdłuż niej (bieg w bok).
func _start_parkour() -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var chest: Vector3 = global_position + Vector3.UP * 1.0
	var reach: float = _capsule.radius + wall_run_reach
	var forward: Vector3 = -global_basis.z
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + forward * reach, 1,
			[get_rid()]))
	if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.3:
		_parkour_side = false
		_parkour_normal = hit["normal"] as Vector3
		return true
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = horizontal.length()
	if speed < parkour_side_min_speed:
		return false
	for side: Vector3 in [global_basis.x, -global_basis.x]:
		hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + side * reach, 1, [get_rid()]))
		if hit.is_empty():
			continue
		var normal: Vector3 = hit["normal"] as Vector3
		if absf(normal.y) > 0.3 or absf((horizontal / speed).dot(normal)) > 0.5:
			continue
		_parkour_side = true
		_parkour_normal = normal
		_parkour_along = (horizontal - normal * horizontal.dot(normal)).normalized()
		_parkour_speed = maxf(speed, wall_run_speed)
		return true
	return false


## Uderzenie z powietrza: kucanie w locie bez linki, wysoko nad ziemią = pikowanie (fala przy lądowaniu).
func _update_ground_pound(on_floor: bool, attached: bool) -> void:
	var crouch: bool = Input.is_action_pressed("crouch")
	var pressed_now: bool = crouch and not _crouch_was_pressed
	_crouch_was_pressed = crouch
	if _pounding:
		if attached:
			_pounding = false
		return
	if not pressed_now or on_floor or attached or _wall_running or _lunge_time > 0.0 \
			or Inventory.get_skill_level(&"mob_ground_pound") <= 0:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * pound_min_height,
			1, [get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return
	_pounding = true
	_pound_start_y = global_position.y
	velocity = Vector3(velocity.x * 0.25, -pound_dive_speed, velocity.z * 0.25)
	Fx.play_sound(Fx.GAS_DASH, -4.0, 0.06)
	add_trauma(0.12)


## Lądowanie po pikowaniu: fala rani i odrzuca wrogów w promieniu z perku; siła rośnie z wysokością spadku.
func _pound_impact() -> void:
	_pounding = false
	var height: float = maxf(0.0, _pound_start_y - global_position.y)
	var radius: float = Inventory.get_skill_value(&"mob_ground_pound")
	var damage: float = clampf(height * pound_damage_per_m, pound_min_damage, pound_max_damage)
	var power: float = clampf(damage / pound_max_damage, 0.3, 1.0)
	var center: Vector3 = global_position
	var hits: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var to_enemy: Vector3 = enemy.global_position - center
		var flat := Vector3(to_enemy.x, 0.0, to_enemy.z)
		if flat.length() > radius or absf(to_enemy.y) > 2.5:
			continue
		var away: Vector3 = flat.normalized() if flat.length() > 0.1 else -global_basis.z
		var falloff: float = lerpf(1.0, 0.5, flat.length() / radius)
		enemy.apply_push(away * pound_force * power * falloff + Vector3.UP * pound_lift * falloff, pound_stun,
				damage * falloff)
		hits += 1
	velocity.x = 0.0
	velocity.z = 0.0
	_slide_left = 0.0
	_show_pound_ring(center, radius)
	Fx.sparks(center + Vector3.UP * 0.1, Vector3.UP, Color(1.0, 0.6, 0.25), 40, 9.0, 0.05, 0.45)
	Fx.play_sound(Fx.GROUND_POUND, 0.0, 0.05)
	add_trauma(0.3 + 0.3 * power)
	ground_pounded.emit(height, hits)


## Rozchodzący się pierścień fali na ziemi.
func _show_pound_ring(center: Vector3, radius: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.85
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.6, 0.25, 0.8)
	mesh.material = material
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(ring)
	ring.global_position = center + Vector3.UP * 0.15
	ring.scale = Vector3(0.3, 0.3, 0.3)
	var tween: Tween = ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(radius, 1.0, radius), 0.3).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(ring.queue_free)


## Martwe oko: celowanie z broni palnej w locie (od poz. 2 krótko także na ziemi) zwalnia cały świat,
## kosztem gazu. Czas mierzony jest w sekundach rzeczywistych (delta / tempo czasu).
func _update_dead_eye(delta: float) -> void:
	# Tempo świata należy teraz do ultimate (Spowolnienie czasu, Znakowanie celów, Meteor).
	if ultimate.controls_time():
		if _dead_eye:
			_dead_eye = false
			dead_eye_changed.emit(false)
		_dead_eye_scale = 1.0
		return
	var real_delta: float = delta / maxf(Engine.time_scale, 0.01)
	var level: int = Inventory.get_skill_level(&"gun_dead_eye")
	var aiming: bool = Input.is_action_pressed("aim") and current_weapon is HitscanWeapon
	if not aiming:
		_dead_eye_ground_left = DEAD_EYE_GROUND_TIME[clampi(level, 0, DEAD_EYE_GROUND_TIME.size() - 1)]
	var on_floor: bool = is_on_floor()
	var enough_gas: bool = gas > 0.0 if _dead_eye else gas >= dead_eye_min_gas
	var active: bool = level > 0 and aiming and enough_gas and health.is_alive() and not _mantling \
			and (not on_floor or _dead_eye_ground_left > 0.0)
	if active:
		if on_floor:
			_dead_eye_ground_left -= real_delta
		gas = maxf(0.0, gas - dead_eye_gas_drain * real_delta)
	if active != _dead_eye:
		_dead_eye = active
		Fx.play_sound(Fx.DEAD_EYE_IN if active else Fx.DEAD_EYE_OUT, -3.0 if active else -8.0, 0.03)
		dead_eye_changed.emit(active)
	var target: float = Inventory.get_skill_value(&"gun_dead_eye") if active else 1.0
	var next: float = move_toward(_dead_eye_scale, target, real_delta / maxf(dead_eye_blend, 0.01))
	if not is_equal_approx(next, _dead_eye_scale) or not is_equal_approx(Fx.get_slow_motion(), next):
		_dead_eye_scale = next
		Fx.set_slow_motion(next)


func _reset_dead_eye() -> void:
	_dead_eye = false
	_dead_eye_scale = 1.0
	_dead_eye_ground_left = 0.0
	if not is_equal_approx(Fx.get_slow_motion(), 1.0):
		Fx.set_slow_motion(1.0)


## Dash gazem: dwa szybkie wciśnięcia gazu (skok + gaz albo gaz + gaz w locie) = zryw w kierunku ruchu
## (bez kierunku — tam, gdzie patrzysz). Kosztuje gaz, ma odnowienie.
func _update_dash(on_floor: bool, wish: Vector3, delta: float) -> void:
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	if not Input.is_action_just_pressed("jump"):
		return
	var double_tap: bool = _clock - _last_gas_tap <= dash_window
	_last_gas_tap = _clock
	var speed: float = Inventory.get_skill_value(&"mob_gas_dash")
	if speed <= 0.0 or on_floor or not double_tap or _dash_cooldown > 0.0 or gas < dash_gas_cost \
			or _wall_running or _lunge_time > 0.0:
		return
	var dir: Vector3 = wish.normalized() if wish.length() > 0.1 else -camera.global_basis.z
	var along: float = velocity.dot(dir)
	velocity += dir * (maxf(speed, along) - along)
	if wish.length() > 0.1:
		velocity.y = maxf(velocity.y, 1.0)
	gas -= dash_gas_cost
	_dash_cooldown = dash_cooldown
	_last_gas_tap = -10.0
	Fx.play_sound(Fx.GAS_DASH, -2.0, 0.06)
	Fx.sparks(global_position + Vector3.UP * 0.9 - dir * 0.6, -dir, Color(1.0, 0.6, 0.25), 18, 8.0, 0.04, 0.25)
	add_trauma(0.15)


## Wślizg: kucanie w biegu (albo przy lądowaniu) zamienia pęd w ślizg z lekkim hamowaniem.
## Zwraca true, gdy ta klatka ruchu po ziemi jest ślizgiem.
func _update_slide(wish: Vector3, delta: float) -> bool:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = horizontal.length()
	if not Input.is_action_pressed("crouch") or speed < crouch_speed:
		_slide_left = 0.0
		return false
	if _slide_left <= 0.0:
		var duration: float = Inventory.get_skill_value(&"mob_slide")
		var starting: bool = Input.is_action_just_pressed("crouch") or not _was_on_floor
		if duration <= 0.0 or not starting or speed < slide_min_speed:
			return false
		_slide_left = duration
		horizontal += horizontal / speed * slide_boost
		Fx.play_sound(Fx.SLIDE, -4.0, 0.08)
		add_trauma(0.06)
	else:
		_slide_left -= delta
		horizontal = horizontal.move_toward(Vector3.ZERO, slide_friction * delta)
		if wish.length() > 0.1 and horizontal.length() > 0.1:
			var angle: float = horizontal.signed_angle_to(wish, Vector3.UP)
			var step: float = slide_steer * delta
			horizontal = horizontal.rotated(Vector3.UP, clampf(angle, -step, step))
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	return true


## Czy gracz trzyma gaz w powietrzu (skok wciśnięty w locie) i ma czym lecieć.
func _wants_boost(on_floor: bool) -> bool:
	var armed: bool = _boost_armed or (Input.is_action_just_pressed("jump") and not on_floor)
	return armed and Input.is_action_pressed("jump") and gas > 0.0


func _update_boost(on_floor: bool, delta: float, zipping: bool = false) -> void:
	if Input.is_action_just_pressed("jump") and not on_floor:
		_boost_armed = true
	if not Input.is_action_pressed("jump"):
		_boost_armed = false
	is_boosting = _boost_armed and gas > 0.0
	var jet: float = Inventory.get_skill_value(&"mob_jetpack")
	is_jetpacking = is_boosting and jet > 0.0 and not zipping and not is_any_hook_attached()
	if is_jetpacking:
		_update_jetpack(jet, delta)
	elif is_boosting:
		if not zipping:
			var forward: Vector3 = -camera.global_basis.z
			velocity += forward * boost_accel * delta
		gas = maxf(0.0, gas - boost_cost * delta)
	elif on_floor:
		gas = minf(gas_max, gas + gas_regen_ground * delta)
	else:
		gas = minf(gas_max, gas + gas_regen_air * delta)


## Jetpack: ciąg w górę do `jetpack_max_rise` i sterowanie WASD względem widoku (w poziomie).
func _update_jetpack(mult: float, delta: float) -> void:
	velocity.y = minf(velocity.y + jetpack_lift * mult * delta, maxf(velocity.y, jetpack_max_rise * mult))
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish: Vector3 = global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	velocity += wish * jetpack_steer * mult * delta
	var level: int = Inventory.get_skill_level(&"mob_jetpack")
	gas = maxf(0.0, gas - boost_cost * JETPACK_GAS_MULT[level] * delta)
	_jet_spark -= delta
	if _jet_spark <= 0.0:
		_jet_spark = 0.05
		Fx.sparks(global_position + Vector3.UP * 0.6 + global_basis.z * 0.25, Vector3.DOWN, Color(1.0, 0.55, 0.2),
				6, 6.0, 0.05, 0.25)


func _update_crouch(delta: float) -> void:
	var wants_crouch: bool = Input.is_action_pressed("crouch") and not _pendulum
	var target: float = crouch_height if wants_crouch else stand_height
	var next: float = move_toward(_capsule.height, target, 6.0 * delta)
	# Wstawanie tylko, gdy nad głową jest miejsce (nie klinujemy się pod kładką).
	if next > _capsule.height and is_on_floor() and _blocked_above(next - _capsule.height):
		next = _capsule.height
	_capsule.height = next
	collision.position.y = _capsule.height * 0.5
	head.position.y = _capsule.height - eye_offset


func _blocked_above(rise: float) -> bool:
	return test_move(global_transform, Vector3.UP * (rise + 0.02))


func _update_camera_effects(delta: float) -> void:
	var t: float = clampf((velocity.length() - fov_min_speed) / (fov_max_speed - fov_min_speed), 0.0, 1.0)
	var blend: float = 1.0 - exp(-6.0 * delta)
	var target_fov: float = lerpf(base_fov, max_fov, t)
	if current_weapon.is_aiming:
		target_fov *= current_weapon.get_fov_mult()
		blend = 1.0 - exp(-14.0 * delta)
	camera.fov = lerpf(camera.fov, target_fov, blend)
	var lateral: float = velocity.dot(global_basis.x)
	var tilt: float = -clampf(lateral / 30.0, -1.0, 1.0) * deg_to_rad(max_tilt_deg)
	if _wall_walking:
		# Zakrzywienie grawitacji: głowa przechyla się od ściany obok (ściana z przodu = bez przechyłu).
		tilt -= _walk_normal.dot(global_basis.x) * deg_to_rad(wall_walk_tilt_deg)
	_trauma = maxf(0.0, _trauma - trauma_decay * delta)
	_shake_time += delta * 30.0
	var shake: float = _trauma * _trauma * deg_to_rad(max_shake_deg)
	camera.rotation.x = shake * sin(_shake_time * 1.13)
	camera.rotation.y = shake * sin(_shake_time * 0.91 + 1.7)
	_tilt = lerpf(_tilt, tilt, blend)
	camera.rotation.z = _tilt + shake * 0.5 * sin(_shake_time * 1.37 + 3.1)


func _set_mouse_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
