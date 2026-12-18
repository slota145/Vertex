class_name Fx
extends RefCounted
## Jednorazowe efekty walki: dźwięki, smugi pocisków, iskry, ślady po kulach, łuski,
## liczby obrażeń, błyski światła i hitstop. Wszystko proceduralne (bez tekstur z dysku),
## tworzone w bieżącej scenie i samo się sprząta.

const RIFLE_SHOT: AudioStream = preload("res://assets/audio/sfx/rifle_shot.wav")
const ENEMY_SHOT: AudioStream = preload("res://assets/audio/sfx/enemy_shot.wav")
const HIT_TICK: AudioStream = preload("res://assets/audio/sfx/hit_tick.wav")
const CRIT_PING: AudioStream = preload("res://assets/audio/sfx/crit_ping.wav")
const PART_BREAK: AudioStream = preload("res://assets/audio/sfx/part_break.wav")
const KILL_BOOM: AudioStream = preload("res://assets/audio/sfx/kill_boom.wav")
const RELOAD: AudioStream = preload("res://assets/audio/sfx/reload.wav")
const DRY_FIRE: AudioStream = preload("res://assets/audio/sfx/dry_fire.wav")
const PLAYER_HURT: AudioStream = preload("res://assets/audio/sfx/player_hurt.wav")
const KATANA_SWING: AudioStream = preload("res://assets/audio/sfx/katana_swing.wav")
const KATANA_HIT: AudioStream = preload("res://assets/audio/sfx/katana_hit.wav")
const KATANA_BLOCK: AudioStream = preload("res://assets/audio/sfx/katana_block.wav")
const WEAPON_SWITCH: AudioStream = preload("res://assets/audio/sfx/weapon_switch.wav")
const LOOT_PICKUP: AudioStream = preload("res://assets/audio/sfx/loot_pickup.wav")
const SCRAP_PICKUP: AudioStream = preload("res://assets/audio/sfx/scrap_pickup.wav")
const LOOT_DELIVER: AudioStream = preload("res://assets/audio/sfx/loot_deliver.wav")
const DRONE_HUM: AudioStream = preload("res://assets/audio/sfx/drone_hum.wav")
const DRONE_BEEP: AudioStream = preload("res://assets/audio/sfx/drone_beep.wav")
const WALL_STEP: AudioStream = preload("res://assets/audio/sfx/wall_step.wav")
const AMMO_PICKUP: AudioStream = preload("res://assets/audio/sfx/ammo_pickup.wav")
const MEDKIT_USE: AudioStream = preload("res://assets/audio/sfx/medkit_use.wav")
const GAS_REFILL: AudioStream = preload("res://assets/audio/sfx/gas_refill.wav")
const SHIELD_HIT: AudioStream = preload("res://assets/audio/sfx/shield_hit.wav")
const SHIELD_BREAK: AudioStream = preload("res://assets/audio/sfx/shield_break.wav")
const SHIELD_RECHARGE: AudioStream = preload("res://assets/audio/sfx/shield_recharge.wav")
const SHOTGUN_SHOT: AudioStream = preload("res://assets/audio/sfx/shotgun_shot.wav")
const SHOTGUN_PUMP: AudioStream = preload("res://assets/audio/sfx/shotgun_pump.wav")
const SHELL_INSERT: AudioStream = preload("res://assets/audio/sfx/shell_insert.wav")
const KATANA_PARRY: AudioStream = preload("res://assets/audio/sfx/katana_parry.wav")
const KATANA_AIR_SLASH: AudioStream = preload("res://assets/audio/sfx/katana_air_slash.wav")
const PSI_PUSH: AudioStream = preload("res://assets/audio/sfx/psi_push.wav")
const PSI_JUMP: AudioStream = preload("res://assets/audio/sfx/psi_jump.wav")
const GAS_DASH: AudioStream = preload("res://assets/audio/sfx/gas_dash.wav")
const SLIDE: AudioStream = preload("res://assets/audio/sfx/slide.wav")
const KATANA_CHARGE: AudioStream = preload("res://assets/audio/sfx/katana_charge.wav")
const KATANA_HEAVY: AudioStream = preload("res://assets/audio/sfx/katana_heavy.wav")
const KATANA_EXECUTE: AudioStream = preload("res://assets/audio/sfx/katana_execute.wav")
const SLINGSHOT: AudioStream = preload("res://assets/audio/sfx/slingshot.wav")
const DEAD_EYE_IN: AudioStream = preload("res://assets/audio/sfx/dead_eye_in.wav")
const DEAD_EYE_OUT: AudioStream = preload("res://assets/audio/sfx/dead_eye_out.wav")
const KATANA_THROW: AudioStream = preload("res://assets/audio/sfx/katana_throw.wav")
const GROUND_POUND: AudioStream = preload("res://assets/audio/sfx/ground_pound.wav")
const BOLT_RELEASE: AudioStream = preload("res://assets/audio/sfx/bolt_release.wav")
const BOLT_PULL: AudioStream = preload("res://assets/audio/sfx/bolt_pull.wav")
const MAG_OUT: AudioStream = preload("res://assets/audio/sfx/mag_out.wav")
const MAG_IN: AudioStream = preload("res://assets/audio/sfx/mag_in.wav")
const MAG_DROP: AudioStream = preload("res://assets/audio/sfx/mag_drop.wav")
const BLACK_HOLE: AudioStream = preload("res://assets/audio/sfx/black_hole.wav")
const ULT_READY: AudioStream = preload("res://assets/audio/sfx/ult_ready.wav")
const ULT_ACTIVATE: AudioStream = preload("res://assets/audio/sfx/ult_activate.wav")
const PISTOL_SHOT: AudioStream = preload("res://assets/audio/sfx/pistol_shot.wav")
const DMR_SHOT: AudioStream = preload("res://assets/audio/sfx/dmr_shot.wav")
const BATTLE_SHOT: AudioStream = preload("res://assets/audio/sfx/battle_shot.wav")
const SNIPER_SHOT: AudioStream = preload("res://assets/audio/sfx/sniper_shot.wav")
const BOLT_OPEN: AudioStream = preload("res://assets/audio/sfx/bolt_open.wav")
const BOLT_CLOSE: AudioStream = preload("res://assets/audio/sfx/bolt_close.wav")
const PISTOL_SLIDE_RACK: AudioStream = preload("res://assets/audio/sfx/pistol_slide_rack.wav")
const PISTOL_SLIDE_RELEASE: AudioStream = preload("res://assets/audio/sfx/pistol_slide_release.wav")
const SCOPE_CAP_FLIP: AudioStream = preload("res://assets/audio/sfx/scope_cap_flip.wav")

const MAX_DECALS: int = 80

static var _decals: Array[Decal] = []
static var _materials: Dictionary = {}
static var _hole_texture: Texture2D
## Zbiorcze liczby obrażeń (śrut): suma per pozycja-trafienia, pokazana w end_number_batch().
static var _batching: bool = false
static var _batch_amount: float = 0.0
static var _batch_crit: bool = false
static var _batch_position: Vector3 = Vector3.ZERO
static var _batch_hits: int = 0
static var _flash_texture: Texture2D
## Bazowe tempo czasu (spowolnienie, np. Martwe oko); hitstop wraca do niego, a nie do 1.
static var _slow_scale: float = 1.0
## Tempo gry z trybu deweloperskiego (`DevPanel`): mnoży spowolnienie, więc Martwe oko i ultimate
## (które wracają do 1) go nie kasują.
static var _game_speed: float = 1.0
static var _hitstops: int = 0


static func container() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.current_scene if tree.current_scene != null else tree.root


static func play_sound(stream: AudioStream, volume_db: float = 0.0, pitch_jitter: float = 0.05) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	container().add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func play_sound_3d(stream: AudioStream, position: Vector3, volume_db: float = 0.0,
		pitch_jitter: float = 0.05, max_distance: float = 120.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.max_distance = max_distance
	player.unit_size = 8.0
	container().add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()


## Świecąca smuga pocisku od `from` do `to`, gasnąca w `lifetime` sekund.
static func tracer(from: Vector3, to: Vector3, color: Color, width: float = 0.012, lifetime: float = 0.06) -> void:
	var length: float = from.distance_to(to)
	if length < 0.05:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	var mesh := CylinderMesh.new()
	mesh.top_radius = width
	mesh.bottom_radius = width
	mesh.height = 1.0
	mesh.radial_segments = 4
	mesh.rings = 1
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	container().add_child(node)
	node.global_transform = _segment_transform(from, to)
	var tween: Tween = node.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, lifetime)
	tween.tween_callback(node.queue_free)


## Wybuch iskier w kierunku `normal`.
static func sparks(position: Vector3, normal: Vector3, color: Color, amount: int = 12,
		speed: float = 7.0, size: float = 0.05, lifetime: float = 0.35) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = amount
	particles.lifetime = lifetime
	particles.local_coords = false
	particles.direction = Vector3.UP
	particles.spread = 55.0
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0, -14, 0)
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	particles.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size, size * 3.0)
	mesh.material = _emissive(color)
	particles.mesh = mesh
	container().add_child(particles)
	particles.global_transform = Transform3D(_basis_with_up(normal), position)
	particles.emitting = true
	particles.get_tree().create_timer(lifetime + 0.3).timeout.connect(particles.queue_free)


## Ślad po kuli na geometrii świata. Najstarsze znikają po przekroczeniu limitu.
static func bullet_hole(position: Vector3, normal: Vector3) -> void:
	var decal := Decal.new()
	decal.texture_albedo = _get_hole_texture()
	var s: float = randf_range(0.14, 0.2)
	decal.size = Vector3(s, 0.3, s)
	decal.cull_mask = 1
	container().add_child(decal)
	var basis: Basis = _basis_with_up(normal).rotated(normal, randf() * TAU)
	decal.global_transform = Transform3D(basis, position)
	_decals.append(decal)
	while _decals.size() > MAX_DECALS:
		var old: Decal = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Łuska wyrzucana z broni (pojedyncza cząstka z grawitacją).
static func casing(position: Vector3, basis: Basis) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.amount = 1
	particles.lifetime = 0.6
	particles.local_coords = false
	particles.direction = Vector3(1.0, 0.8, 0.3)
	particles.spread = 12.0
	particles.initial_velocity_min = 2.0
	particles.initial_velocity_max = 3.2
	particles.gravity = Vector3(0, -12, 0)
	particles.angular_velocity_min = 400.0
	particles.angular_velocity_max = 900.0
	particles.particle_flag_align_y = false
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.012, 0.012, 0.035)
	mesh.material = _emissive(Color(0.95, 0.7, 0.3), 0.4)
	particles.mesh = mesh
	container().add_child(particles)
	particles.global_transform = Transform3D(basis, position)
	particles.emitting = true
	particles.get_tree().create_timer(1.0).timeout.connect(particles.queue_free)


## Liczba obrażeń unosząca się nad punktem trafienia.
## Od teraz liczby obrażeń są sumowane w jedną (do end_number_batch()).
static func begin_number_batch() -> void:
	_batching = true
	_batch_amount = 0.0
	_batch_crit = false
	_batch_position = Vector3.ZERO
	_batch_hits = 0


## Pokazuje sumę obrażeń z partii w średnim punkcie trafień.
static func end_number_batch() -> void:
	_batching = false
	if _batch_hits > 0:
		damage_number(_batch_position / _batch_hits, _batch_amount, _batch_crit)


static func damage_number(position: Vector3, amount: float, crit: bool) -> void:
	if _batching:
		_batch_amount += amount
		_batch_crit = _batch_crit or crit
		_batch_position += position
		_batch_hits += 1
		return
	var label := Label3D.new()
	label.text = "%d" % roundi(amount)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 56 if crit else 40
	label.outline_size = 12
	label.modulate = Color(1.0, 0.6, 0.15) if crit else Color(1, 1, 1)
	label.outline_modulate = Color(0, 0, 0, 0.8)
	container().add_child(label)
	var offset := Vector3(randf_range(-0.25, 0.25), 0.2, randf_range(-0.25, 0.25))
	label.global_position = position + offset
	var tween: Tween = label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", label.global_position + Vector3(0, 0.9, 0), 0.6) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.25).set_delay(0.4)
	tween.chain().tween_callback(label.queue_free)


## Krótki błysk światła (wybuch, strzał wroga).
static func flash_light(position: Vector3, color: Color, energy: float = 4.0, light_range: float = 6.0,
		lifetime: float = 0.08) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	container().add_child(light)
	light.global_position = position
	var tween: Tween = light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, lifetime)
	tween.tween_callback(light.queue_free)


## Zamrożenie czasu na ułamek sekundy, żeby zabicie było odczuwalne.
static func hitstop(duration: float = 0.06, time_scale: float = 0.05) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	_hitstops += 1
	Engine.time_scale = minf(time_scale, _get_time_scale())
	await tree.create_timer(duration, true, false, true).timeout
	_hitstops -= 1
	if _hitstops <= 0:
		_hitstops = 0
		Engine.time_scale = _get_time_scale()


## Spowolnienie świata (1 = normalnie): tempo czasu i lekko obniżony dźwięk.
static func set_slow_motion(scale: float) -> void:
	_slow_scale = clampf(scale, 0.01, 1.0)
	if _hitstops == 0:
		Engine.time_scale = _get_time_scale()
	AudioServer.playback_speed_scale = lerpf(1.0, _slow_scale, 0.5)


static func get_slow_motion() -> float:
	return _slow_scale


## Tempo gry (tryb deweloperski, 1 = normalnie): mnożnik nałożony na spowolnienie.
static func set_game_speed(speed: float) -> void:
	_game_speed = clampf(speed, 0.05, 4.0)
	if _hitstops == 0:
		Engine.time_scale = _get_time_scale()


static func get_game_speed() -> float:
	return _game_speed


static func _get_time_scale() -> float:
	return _slow_scale * _game_speed


## Zamienia węzeł wizualny w fizyczny złom: dostaje bryłę, impuls i znika po chwili.
static func debris(visual: Node3D, size: Vector3, impulse: Vector3, lifetime: float = 6.0) -> void:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = maxf(0.5, size.x * size.y * size.z * 40.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size.max(Vector3(0.05, 0.05, 0.05))
	shape.shape = box
	body.add_child(shape)
	var xform: Transform3D = visual.global_transform
	container().add_child(body)
	body.global_transform = xform
	visual.reparent(body, true)
	body.apply_impulse(impulse * body.mass, Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), 0.0))
	body.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	var tween: Tween = body.create_tween()
	tween.tween_interval(lifetime)
	tween.tween_property(visual, "scale", Vector3(0.01, 0.01, 0.01), 0.4)
	tween.tween_callback(body.queue_free)


## Losowy kierunek w stożku o połowie kąta `angle` (radiany) wokół `dir`.
static func random_in_cone(dir: Vector3, angle: float) -> Vector3:
	if angle <= 0.0:
		return dir
	var theta: float = angle * sqrt(randf())
	var phi: float = randf() * TAU
	var up: Vector3 = Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	var local := Vector3(sin(theta) * cos(phi), sin(theta) * sin(phi), -cos(theta))
	return (basis * local).normalized()


## Tekstura błysku z lufy: gwiazda z miękkim środkiem.
static func get_flash_texture() -> Texture2D:
	if _flash_texture != null:
		return _flash_texture
	var n: int = 64
	var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y: int in n:
		for x: int in n:
			var p := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
			var r: float = p.length()
			var angle: float = p.angle()
			var spikes: float = pow(absf(cos(angle * 3.0)), 12.0) * 0.6
			var a: float = clampf(1.0 - r / (0.45 + spikes), 0.0, 1.0)
			a = a * a
			image.set_pixel(x, y, Color(1, 1, 1, a))
	_flash_texture = ImageTexture.create_from_image(image)
	return _flash_texture


static func _get_hole_texture() -> Texture2D:
	if _hole_texture != null:
		return _hole_texture
	var n: int = 32
	var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y: int in n:
		for x: int in n:
			var r: float = Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var core: float = clampf(1.0 - r / 0.35, 0.0, 1.0)
			var ring: float = clampf(1.0 - absf(r - 0.5) / 0.3, 0.0, 1.0) * 0.5
			image.set_pixel(x, y, Color(0.05, 0.05, 0.05, clampf(core + ring, 0.0, 0.95)))
	_hole_texture = ImageTexture.create_from_image(image)
	return _hole_texture


static func _emissive(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var key: String = "%s_%s" % [color.to_html(), energy]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	_materials[key] = mat
	return mat


## Transformacja cylindra o wysokości 1 rozciągniętego między dwoma punktami.
static func _segment_transform(a: Vector3, b: Vector3) -> Transform3D:
	var length: float = a.distance_to(b)
	var y: Vector3 = (b - a) / length
	var helper: Vector3 = Vector3.UP if absf(y.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x: Vector3 = y.cross(helper).normalized()
	var z: Vector3 = x.cross(y)
	return Transform3D(Basis(x, y * length, z), (a + b) * 0.5)


static func _basis_with_up(up: Vector3) -> Basis:
	var y: Vector3 = up.normalized()
	var helper: Vector3 = Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
	var x: Vector3 = helper.cross(y).normalized()
	var z: Vector3 = x.cross(y)
	return Basis(x, y, z)
