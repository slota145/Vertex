class_name GrappleHook
extends Node3D
## Jedna linka z hakiem zamontowana na biodrze gracza.
## Gracz woła `tick()`, `apply_forces()` i `get_correction()` ze swojej pętli fizyki,
## żeby kolejność obliczeń była pod jego kontrolą.
## Nowy strzał czeka, aż hak wróci do biodra (wciśnięcie jest zapamiętane); z perkiem Podwójne linki
## (`instant_refire`) nowy hak wylatuje od razu z biodra, a `flight_mult` przyspiesza jego lot.
## Hak w wroga (perki progu III mobilności): gdy `enemy_filter` jest ustawiony, hak łapie też części wrogów,
## których filtr dopuszcza; leci za ruchomym celem, a zaczepiony trzyma się wroga (`anchor_enemy`, ruchoma
## kotwica) i emituje `enemy_hooked`. Śmierć wroga zrywa linkę.

signal enemy_hooked(enemy: Enemy, part: EnemyPart, point: Vector3)

enum State { IDLE, FLYING, ATTACHED, RETRACTING }

## Warstwa kolizji `world`: hak łapie się tylko geometrii poziomu.
const WORLD_MASK: int = 1
## Warstwa `hitbox`: części wrogów (Area3D).
const HITBOX_MASK: int = 8

## -1 = lewa linka, 1 = prawa.
@export_range(-1, 1, 2) var side: int = -1
## O ile stopni od środka ekranu celuje linka (lewa w lewo, prawa w prawo).
@export var aim_angle_deg: float = 15.0
@export var max_range: float = 70.0
@export var hook_speed: float = 220.0
@export var retract_speed: float = 260.0
## Prędkość zwijania linki (m/s), czyli jak mocno linka przyciąga gracza.
@export var reel_speed: float = 9.0
## Dodatkowe przyspieszenie w stronę haka (m/s²).
@export var pull_accel: float = 34.0
@export var min_rope_length: float = 1.5
## Pozycja wyrzutni względem stóp gracza (x jest mnożone przez `side`).
@export var hip_offset: Vector3 = Vector3(0.28, 0.95, -0.05)
@export var rope_color: Color = Color(1.0, 0.45, 0.1)

var state: State = State.IDLE
var anchor: Vector3 = Vector3.ZERO
var rope_length: float = 0.0
var has_target: bool = false
var target_point: Vector3 = Vector3.ZERO
var target_distance: float = 0.0
## Tryb wahadła: linka trzyma długość (bez zwijania i przyciągania), tylko nie daje się oddalić.
var held: bool = false
## Podwójne linki: nowy hak od razu z biodra (bez czekania na powrót starego) i mnożnik prędkości lotu.
var instant_refire: bool = false
var flight_mult: float = 1.0
## Hak w wroga: `func(enemy: Enemy) -> bool` — czy hak może złapać tego wroga (pusty = tylko świat).
var enemy_filter: Callable
## Wróg pod celownikiem linki (null = cel to świat albo brak).
var target_enemy: Enemy
var target_part: EnemyPart
## Wróg, którego trzyma zaczepiony hak (ruchoma kotwica).
var anchor_enemy: Enemy
## Ruchome ciało świata (grupa `Train.MOVING_GROUP`, np. wagon), o które zaczepiona jest linka: kotwica
## jedzie razem z nim (punkt w jego układzie).
var anchor_body: Node3D
## Ruchome ciało pod celownikiem linki (null = statyczny świat albo brak celu).
var target_body: Node3D
## Przyciąganie wroga: linka nie zwija się i nie ciągnie gracza (to wróg leci do gracza).
var reel_locked: bool = false

var _body: CharacterBody3D
var _camera: Camera3D
var _hook_pos: Vector3 = Vector3.ZERO
var _goal: Vector3 = Vector3.ZERO
var _will_attach: bool = false
## Strzał wciśnięty, gdy hak jeszcze wracał: wystrzeli po powrocie.
var _fire_queued: bool = false
var _goal_enemy: Enemy
var _goal_part: EnemyPart
## Punkt zaczepienia w układzie wroga (wróg się rusza i obraca).
var _enemy_local: Vector3 = Vector3.ZERO
var _goal_body: Node3D
var _body_local: Vector3 = Vector3.ZERO
var _rope: MeshInstance3D
var _head: MeshInstance3D


func _process(_delta: float) -> void:
	_update_visuals()


func setup(body: CharacterBody3D, camera: Camera3D) -> void:
	_body = body
	_camera = camera
	_build_visuals()


func is_attached() -> bool:
	return state == State.ATTACHED


func get_hip_position() -> Vector3:
	return _body.global_transform * Vector3(hip_offset.x * side, hip_offset.y, hip_offset.z)


## Kierunek celowania linki: przód kamery obrócony w bok o `aim_angle_deg`.
func get_aim_direction() -> Vector3:
	var local_dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(aim_angle_deg) * -side)
	return (_camera.global_basis * local_dir).normalized()


## Aktualna odległość: do zaczepienia, gdy linka jest zaczepiona, w przeciwnym razie do celu.
func get_display_distance() -> float:
	if state == State.ATTACHED:
		return get_hip_position().distance_to(anchor)
	return target_distance


func fire() -> void:
	if state == State.FLYING or state == State.ATTACHED:
		return
	if state == State.RETRACTING and not instant_refire:
		_fire_queued = true
		return
	_fire_queued = false
	_hook_pos = get_hip_position()
	_goal_enemy = target_enemy if has_target else null
	_goal_part = target_part if has_target else null
	if _goal_enemy != null:
		_enemy_local = _goal_enemy.global_transform.affine_inverse() * target_point
	_goal_body = target_body if has_target and _goal_enemy == null else null
	if _goal_body != null:
		_body_local = _goal_body.global_transform.affine_inverse() * target_point
	if has_target:
		_goal = target_point
		_will_attach = true
	else:
		_goal = _camera.global_position + get_aim_direction() * max_range
		_will_attach = false
	state = State.FLYING


func release() -> void:
	_fire_queued = false
	anchor_enemy = null
	_goal_enemy = null
	anchor_body = null
	_goal_body = null
	reel_locked = false
	if state == State.FLYING or state == State.ATTACHED:
		state = State.RETRACTING


## Czy strzał czeka na powrót haka.
func is_fire_queued() -> bool:
	return _fire_queued


func tick(delta: float) -> void:
	_update_targeting()
	match state:
		State.FLYING:
			if _goal_enemy != null:
				# Hak leci za ruchomym celem; martwy cel = pudło.
				if not is_instance_valid(_goal_enemy) or not _goal_enemy.is_alive():
					_goal_enemy = null
					_will_attach = false
				else:
					_goal = _goal_enemy.global_transform * _enemy_local
			elif _goal_body != null:
				if is_instance_valid(_goal_body):
					_goal = _goal_body.global_transform * _body_local
				else:
					_goal_body = null
			_hook_pos = _hook_pos.move_toward(_goal, hook_speed * flight_mult * delta)
			if _hook_pos.distance_to(_goal) < 0.01:
				if _will_attach:
					state = State.ATTACHED
					anchor = _goal
					rope_length = get_hip_position().distance_to(anchor)
					if _goal_enemy != null:
						anchor_enemy = _goal_enemy
						_goal_enemy = null
						enemy_hooked.emit(anchor_enemy, _goal_part, anchor)
					elif _goal_body != null:
						anchor_body = _goal_body
						_goal_body = null
				else:
					state = State.RETRACTING
		State.ATTACHED:
			if anchor_enemy != null:
				if not is_instance_valid(anchor_enemy) or not anchor_enemy.is_alive():
					release()
					return
				anchor = anchor_enemy.global_transform * _enemy_local
			elif anchor_body != null:
				if not is_instance_valid(anchor_body):
					release()
					return
				anchor = anchor_body.global_transform * _body_local
			_hook_pos = anchor
			if get_hip_position().distance_to(anchor) > max_range * 1.5:
				release()
		State.RETRACTING:
			var hip: Vector3 = get_hip_position()
			_hook_pos = _hook_pos.move_toward(hip, retract_speed * delta)
			if _hook_pos.distance_to(hip) < 0.3:
				state = State.IDLE
				if _fire_queued:
					fire()


## Zwija linkę, przyciąga gracza i usuwa prędkość „od haka”, gdy linka jest napięta.
func apply_forces(velocity: Vector3, delta: float, reel_mult: float) -> Vector3:
	if state != State.ATTACHED:
		return velocity
	if reel_locked:
		return velocity
	if not held:
		rope_length = maxf(min_rope_length, rope_length - reel_speed * reel_mult * delta)
	var to_anchor: Vector3 = anchor - get_hip_position()
	var dist: float = to_anchor.length()
	if dist < 0.01:
		return velocity
	var dir: Vector3 = to_anchor / dist
	if not held:
		velocity += dir * pull_accel * reel_mult * delta
	if dist >= rope_length:
		var radial: float = velocity.dot(dir)
		if radial < 0.0:
			velocity -= dir * radial
	return velocity


## Skraca linkę do bieżącej odległości (np. gdy gracz sam wbiega po ścianie do kotwicy).
func snap_rope() -> void:
	if state != State.ATTACHED:
		return
	var dist: float = get_hip_position().distance_to(anchor)
	rope_length = clampf(dist, min_rope_length, rope_length)


## Przesunięcie potrzebne, żeby gracz nie był dalej od haka niż długość linki.
func get_correction() -> Vector3:
	if state != State.ATTACHED or reel_locked:
		return Vector3.ZERO
	var to_anchor: Vector3 = anchor - get_hip_position()
	var dist: float = to_anchor.length()
	if dist <= rope_length or dist < 0.01:
		return Vector3.ZERO
	return to_anchor / dist * (dist - rope_length)


func _update_targeting() -> void:
	var from: Vector3 = _camera.global_position
	var to: Vector3 = from + get_aim_direction() * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK, [_body.get_rid()])
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(query)
	has_target = not hit.is_empty()
	target_enemy = null
	target_part = null
	target_body = null
	if has_target:
		var collider := hit.get("collider") as Node3D
		if collider != null and collider.is_in_group(Train.MOVING_GROUP):
			target_body = collider
	if enemy_filter.is_valid():
		# Część wroga bliżej niż świat i dopuszczona przez filtr (perk, broń w dłoni).
		var end: Vector3 = hit["position"] as Vector3 if has_target else to
		var enemy_query := PhysicsRayQueryParameters3D.create(from, end, HITBOX_MASK)
		enemy_query.collide_with_areas = true
		enemy_query.collide_with_bodies = false
		var enemy_hit: Dictionary = space.intersect_ray(enemy_query)
		var part := enemy_hit.get("collider") as EnemyPart
		if part != null and not part.destroyed:
			var enemy: Enemy = part.get_enemy()
			if enemy != null and enemy.is_alive() and enemy_filter.call(enemy) as bool:
				hit = enemy_hit
				has_target = true
				target_enemy = enemy
				target_part = part
	if has_target:
		target_point = hit["position"] as Vector3
		target_distance = from.distance_to(target_point)
	else:
		target_distance = 0.0


func _build_visuals() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = rope_color
	mat.emission_enabled = true
	mat.emission = rope_color
	mat.emission_energy_multiplier = 2.0

	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.02
	cylinder.bottom_radius = 0.02
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	cylinder.rings = 1
	cylinder.material = mat
	_rope = MeshInstance3D.new()
	_rope.mesh = cylinder
	_rope.top_level = true
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rope)

	var box := BoxMesh.new()
	box.size = Vector3(0.18, 0.18, 0.18)
	box.material = mat
	_head = MeshInstance3D.new()
	_head.mesh = box
	_head.top_level = true
	_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_head)
	_update_visuals()


func _update_visuals() -> void:
	if _rope == null:
		return
	var shown: bool = state != State.IDLE
	_rope.visible = shown
	# Wahadło: linka jaśnieje (napięta, stała długość).
	var mat := (_rope.mesh as CylinderMesh).material as StandardMaterial3D
	var color: Color = rope_color.lerp(Color(1, 1, 1), 0.55) if held and state == State.ATTACHED else rope_color
	if mat.albedo_color != color:
		mat.albedo_color = color
		mat.emission = color
	_head.visible = shown
	if not shown:
		return
	var a: Vector3 = get_hip_position()
	var b: Vector3 = _hook_pos
	var length: float = a.distance_to(b)
	if length < 0.01:
		_rope.visible = false
		return
	var y: Vector3 = (b - a) / length
	var helper: Vector3 = Vector3.UP if absf(y.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x: Vector3 = y.cross(helper).normalized()
	var z: Vector3 = x.cross(y)
	_rope.global_transform = Transform3D(Basis(x, y * length, z), (a + b) * 0.5)
	_head.global_position = b
