class_name PsiAbilities
extends Node
## Psi-energia gracza i aktywne zdolności psioniki (tworzona w `Player._ready`, `Player.psi`).
## Zdolności siedzą w slotach `Inventory.ability_slots` (akcje `ability_1`, `ability_2`).
## Energia odnawia się po chwili od użycia i rośnie za zniszczone maszyny. Liczby: `resources/skills/psi.tres`.

signal ability_used(id: StringName)
signal ability_failed(id: StringName, reason: String)

const COLOR_PSI := Color(0.78, 0.5, 1.0)
const PUSH: StringName = &"psi_push"
const JUMP: StringName = &"psi_antigrav_jump"
const ACTIONS: Array[StringName] = [&"ability_1", &"ability_2"]
const SHORT_NAMES: Dictionary = {&"psi_push": "PCHNIĘCIE", &"psi_antigrav_jump": "ANTYGRAWITACJA"}

var energy: float = 0.0

var _player: Player
## id zdolności -> pozostałe odnowienie (s)
var _cooldowns: Dictionary = {}
var _regen_wait: float = 0.0


func setup(player: Player) -> void:
	_player = player
	energy = get_data().max_energy
	EventBus.enemy_killed.connect(_on_enemy_killed)


func get_data() -> PsiData:
	return Inventory.get_psi_data()


## Wołane w pętli fizyki gracza: odnowienia, energia i przyciski zdolności.
func tick(delta: float) -> void:
	for id: Variant in _cooldowns.keys():
		_cooldowns[id] = maxf(0.0, (_cooldowns[id] as float) - delta)
	_regen_wait -= delta
	if _regen_wait <= 0.0:
		energy = minf(get_data().max_energy, energy + get_data().regen_rate * delta)
	for slot: int in ACTIONS.size():
		if Input.is_action_just_pressed(ACTIONS[slot]):
			use_slot(slot)


func get_ratio() -> float:
	return energy / get_data().max_energy


## Czy gracz ma jakąkolwiek aktywną zdolność w slotach (HUD pokazuje wtedy pasek psi).
func has_abilities() -> bool:
	for slot: int in Inventory.ABILITY_SLOTS:
		if Inventory.get_ability(slot) != &"":
			return true
	return false


func reset() -> void:
	energy = get_data().max_energy
	_cooldowns.clear()
	_regen_wait = 0.0


func use_slot(slot: int) -> bool:
	var id: StringName = Inventory.get_ability(slot)
	if id == &"":
		ability_failed.emit(id, "pusty slot — przypisz zdolność w bazie (ROZWÓJ)")
		return false
	return use(id)


func use(id: StringName) -> bool:
	var reason: String = get_block_reason(id)
	if reason != "":
		ability_failed.emit(id, reason)
		return false
	match id:
		PUSH:
			_push()
		JUMP:
			_antigrav_jump()
	energy -= get_cost(id)
	_cooldowns[id] = get_cooldown(id)
	_regen_wait = get_data().regen_delay
	ability_used.emit(id)
	return true


## Powód, dla którego zdolności nie da się teraz użyć ("" = można).
func get_block_reason(id: StringName) -> String:
	if id != PUSH and id != JUMP:
		return "wkrótce"
	if Inventory.get_skill_level(id) <= 0:
		return "nie masz tej zdolności"
	if not _player.health.is_alive():
		return "nie żyjesz"
	if get_cooldown_left(id) > 0.0:
		return "odnawia się"
	if energy < get_cost(id):
		return "za mało psi-energii"
	return ""


func get_cost(id: StringName) -> float:
	return get_data().push_cost if id == PUSH else get_data().jump_cost


func get_cooldown(id: StringName) -> float:
	return get_data().push_cooldown if id == PUSH else get_data().jump_cooldown


func get_cooldown_left(id: StringName) -> float:
	return _cooldowns.get(id, 0.0) as float


## Psi-pchnięcie: fala w stożku przed graczem odrzuca i oszałamia wrogów (z krawędzi dachu — w przepaść).
func _push() -> void:
	var data: PsiData = get_data()
	var mult: float = maxf(1.0, Inventory.get_skill_value(PUSH))
	var reach: float = data.push_range * mult
	var camera: Camera3D = _player.camera
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var flat := Vector3(forward.x, 0.0, forward.z)
	flat = flat.normalized() if flat.length_squared() > 0.001 else -_player.global_basis.z
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var to_enemy: Vector3 = enemy.get_aim_point() - origin
		var dist: float = to_enemy.length()
		if dist > reach + 0.5 or rad_to_deg(forward.angle_to(to_enemy)) > data.push_cone_deg * 0.5:
			continue
		var away := Vector3(to_enemy.x, 0.0, to_enemy.z)
		away = away.normalized() if away.length_squared() > 0.01 else flat
		var falloff: float = lerpf(1.0, 0.6, clampf(dist / reach, 0.0, 1.0))
		enemy.apply_push(away * data.push_force * mult * falloff + Vector3.UP * data.push_lift, data.push_stun,
				data.push_damage)
	_show_wave(origin + forward * 0.8, forward, reach)
	Fx.play_sound(Fx.PSI_PUSH, -1.0, 0.05)
	_player.add_trauma(0.25)


## Skok antygrawitacyjny: wybicie w górę (także w locie i na lince).
func _antigrav_jump() -> void:
	var lift: float = Inventory.get_skill_value(JUMP)
	_player.velocity.y = maxf(_player.velocity.y, lift)
	Fx.sparks(_player.global_position + Vector3.UP * 0.1, Vector3.UP, COLOR_PSI, 36, 7.0, 0.05, 0.45)
	Fx.flash_light(_player.global_position + Vector3.UP * 0.5, COLOR_PSI, 3.0, 6.0, 0.25)
	Fx.play_sound(Fx.PSI_JUMP, -2.0, 0.05)
	_player.add_trauma(0.12)


## Rozszerzający się fioletowy stożek fali.
func _show_wave(origin: Vector3, forward: Vector3, reach: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.15
	mesh.bottom_radius = tan(deg_to_rad(get_data().push_cone_deg * 0.5))
	mesh.height = 1.0
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(COLOR_PSI, 0.35)
	var wave := MeshInstance3D.new()
	wave.mesh = mesh
	wave.material_override = material
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Fx.container().add_child(wave)
	# Oś Y walca = kierunek fali; wierzchołek przy graczu.
	var up: Vector3 = Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var basis := Basis.looking_at(-forward, up) * Basis(Vector3.RIGHT, -PI * 0.5)
	wave.global_transform = Transform3D(basis.scaled(Vector3.ONE * 0.5), origin + forward * 0.25)
	var tween: Tween = wave.create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(wave):
			wave.global_transform = Transform3D(basis.scaled(Vector3.ONE * t), origin + forward * t * 0.5),
			0.5, reach, 0.28)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(wave.queue_free)
	for i: int in 6:
		var dir: Vector3 = Fx.random_in_cone(forward, deg_to_rad(get_data().push_cone_deg * 0.4))
		Fx.sparks(origin + dir * reach * 0.5, dir, COLOR_PSI, 8, 9.0, 0.04, 0.3)


func _on_enemy_killed(_enemy: Node3D, _killer: Node) -> void:
	energy = minf(get_data().max_energy, energy + get_data().kill_bonus)
