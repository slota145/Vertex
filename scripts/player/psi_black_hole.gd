class_name PsiBlackHole
extends Node3D
## Czarna dziura (psionika): przez `bh_duration` s wsysa wrogów z promienia `radius` i trzyma ich w powietrzu
## wokół środka (bez AI, `Enemy.apply_pull`), co `bh_tick` rani; na koniec zapada się i rozrzuca złapanych
## wybuchem (`Enemy.apply_push`), więc z dachu lecą w przepaść.

signal collapsed(hits: int)

const COLOR := Color(0.78, 0.5, 1.0)
## Wrogowie krążą wokół środka w takiej odległości (nie zlewają się w jeden punkt).
const HOLD_RADIUS: float = 1.3
## Prędkość wirowania wokół środka (m/s).
const SWIRL_SPEED: float = 2.5

var radius: float = 7.0

var _data: PsiData
var _left: float = 0.0
var _tick_left: float = 0.0
var _caught: Array[Enemy] = []
var _rings: Array[Node3D] = []
var _light: OmniLight3D
var _hum: AudioStreamPlayer3D
var _spark_timer: float = 0.0


func setup(data: PsiData, pull_radius: float) -> void:
	_data = data
	radius = pull_radius
	_left = data.bh_duration
	_tick_left = data.bh_tick
	add_to_group("psi_black_hole")
	_build_visual()


func get_time_left() -> float:
	return _left


## Wrogowie złapani przez pole (do testów i HUD-u).
func get_caught() -> Array[Enemy]:
	return _caught


func _physics_process(delta: float) -> void:
	_left -= delta
	_tick_left -= delta
	var damage: float = 0.0
	if _tick_left <= 0.0:
		_tick_left += _data.bh_tick
		damage = _data.bh_dps * _data.bh_tick
	var center: Vector3 = global_position
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.is_held():
			continue
		var to_center: Vector3 = center - enemy.get_aim_point()
		var dist: float = to_center.length()
		if dist > radius and not _caught.has(enemy):
			continue
		if not _caught.has(enemy):
			_caught.append(enemy)
		var pull := Vector3.ZERO
		if dist > 0.05:
			var inward: Vector3 = to_center / dist
			pull = inward * minf(_data.bh_pull_speed, (dist - HOLD_RADIUS) * 4.0)
			var swirl: Vector3 = inward.cross(Vector3.UP)
			if swirl.length_squared() > 0.01:
				pull += swirl.normalized() * SWIRL_SPEED
		# Odrzut dokłada grawitację w tej samej klatce: pole ją znosi, więc złapani naprawdę lewitują.
		pull += Vector3.UP * Enemy.KNOCKBACK_GRAVITY * delta
		enemy.apply_pull(pull, 0.4, damage)
	_animate(delta)
	if _left <= 0.0:
		_collapse()


## Zapadnięcie: złapani (i ci, którzy są jeszcze w promieniu) lecą na zewnątrz z obrażeniami.
func _collapse() -> void:
	var center: Vector3 = global_position
	var hits: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var offset: Vector3 = enemy.get_aim_point() - center
		if offset.length() > radius and not _caught.has(enemy):
			continue
		var away := Vector3(offset.x, 0.0, offset.z)
		away = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		enemy.apply_push(away * _data.bh_burst_force + Vector3.UP * 4.0, _data.bh_burst_stun, _data.bh_burst_damage)
		hits += 1
	Fx.sparks(center, Vector3.UP, COLOR, 60, 14.0, 0.07, 0.6)
	Fx.flash_light(center, COLOR, 10.0, radius * 2.0, 0.3)
	Fx.play_sound_3d(Fx.KILL_BOOM, center, 2.0, 0.05, 150.0)
	Fx.play_sound_3d(Fx.PSI_PUSH, center, 0.0, 0.05, 150.0)
	collapsed.emit(hits)
	queue_free()


func _animate(delta: float) -> void:
	var life: float = clampf(_left / _data.bh_duration, 0.0, 1.0)
	for i: int in _rings.size():
		_rings[i].rotate_object_local(Vector3.UP, (5.0 + i * 3.0) * delta)
	var pulse: float = 1.0 + 0.08 * sin(_left * 18.0)
	scale = Vector3.ONE * pulse * lerpf(1.25, 1.0, life)
	_light.light_energy = 3.0 + 2.0 * sin(_left * 9.0)
	_spark_timer -= delta
	if _spark_timer <= 0.0:
		_spark_timer = 0.08
		# Iskry z brzegu pola lecą do środka.
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)).normalized()
		var edge: Vector3 = global_position + dir * radius * randf_range(0.4, 0.9)
		Fx.sparks(edge, -dir, COLOR, 4, 6.0, 0.04, 0.5)


func _build_visual() -> void:
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.5
	core_mesh.height = 1.0
	core_mesh.radial_segments = 24
	core_mesh.rings = 12
	var core_material := StandardMaterial3D.new()
	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_material.albedo_color = Color(0.02, 0.0, 0.04)
	core_mesh.material = core_material
	var core := MeshInstance3D.new()
	core.mesh = core_mesh
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	# Poświata wokół jądra.
	var glow_mesh := SphereMesh.new()
	glow_mesh.radius = 0.95
	glow_mesh.height = 1.9
	glow_mesh.radial_segments = 24
	glow_mesh.rings = 12
	var glow_material := StandardMaterial3D.new()
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_material.albedo_color = Color(COLOR, 0.25)
	glow_mesh.material = glow_material
	var glow := MeshInstance3D.new()
	glow.mesh = glow_mesh
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)
	# Dyski akrecyjne w różnych nachyleniach.
	var tilts: Array[Vector3] = [Vector3(0.35, 0.0, 0.0), Vector3(-0.5, 0.0, 0.9), Vector3(1.2, 0.0, -0.3)]
	for i: int in tilts.size():
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.75 + i * 0.25
		ring_mesh.outer_radius = 0.85 + i * 0.25
		ring_mesh.rings = 32
		ring_mesh.ring_segments = 6
		var ring_material := StandardMaterial3D.new()
		ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_material.albedo_color = Color(COLOR.lightened(0.2 * i), 0.85 - i * 0.2)
		ring_mesh.material = ring_material
		var holder := Node3D.new()
		holder.rotation = tilts[i]
		add_child(holder)
		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ring)
		_rings.append(ring)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = radius
	_light.light_energy = 3.0
	add_child(_light)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Fx.BLACK_HOLE
	_hum.volume_db = 0.0
	_hum.max_distance = 120.0
	add_child(_hum)
	_hum.play()
