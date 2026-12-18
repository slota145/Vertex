class_name GameTextures
## Dostęp do tekstur z `assets/textures/` (przerabia je `tools/textures/process_textures.py`):
## ikony umiejętności i przedmiotów, kafle materiałów triplanarnych (`apply_tile`) i materiały powierzchni
## miasta bez UV (`world_material`, shader `world_surface.gdshader`: ściany / góra / spód wg normalnej).

const ROOT := "res://assets/textures/"
const WORLD_SHADER := "res://assets/shaders/world_surface.gdshader"

static var _cache: Dictionary = {}
static var _world_shader: Shader
static var _noise: NoiseTexture2D


## Ikona perku albo zdolności (`icons/skills/<id>.png`); null, gdy jej nie ma.
static func skill_icon(id: StringName) -> Texture2D:
	return _load("icons/skills/%s.png" % id)


## Ikona przedmiotu albo slotu modułu (`icons/items/<id>.png`, np. „medkit”, „slot_barrel”).
static func item_icon(id: StringName) -> Texture2D:
	return _load("icons/items/%s.png" % id)


## Tekstura po ścieżce względem `assets/textures/` (z rozszerzeniem); null, gdy pliku nie ma.
static func get_texture(path: String) -> Texture2D:
	return _load(path)


## Nakłada kafel `name` (bez rozszerzenia, np. „city/concrete”) na materiał: albedo z `.jpg`,
## normal mapa z `_n.jpg`, jeśli jest. Mapowanie triplanarne w świecie, `meters` = metry na kafel.
## Kolor albedo materiału zostaje jako odcień.
static func apply_tile(mat: StandardMaterial3D, name: String, meters: float = 4.0, normal_scale: float = 1.0) -> void:
	var albedo: Texture2D = _load(name + ".jpg")
	if albedo == null:
		albedo = _load(name + ".png")
	if albedo == null:
		return
	mat.albedo_texture = albedo
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / meters
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var normal: Texture2D = _load(name + "_n.jpg")
	if normal != null and normal_scale > 0.0:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = normal_scale


## Materiał powierzchni miasta bez UV: kafel `side` na ścianach (`side_tile` = metry na kafel: szerokość,
## wysokość), `top` na górze i `bottom` na spodzie (puste = jak ściany; `*_tile` 0 = szerokość kafla ścian).
## Maska okien `<side>_em.jpg` trafia do emisji (świeci dopiero z `lit_chance` i `emission_energy`).
static func world_material(side: String, side_tile: Vector2 = Vector2(4.0, 4.0), top: String = "",
		top_tile: float = 0.0, bottom: String = "", bottom_tile: float = 0.0) -> ShaderMaterial:
	if _world_shader == null:
		_world_shader = load(WORLD_SHADER) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _world_shader
	_set_tile(mat, "side", side)
	_set_tile(mat, "top", side if top.is_empty() else top)
	_set_tile(mat, "bottom", side if bottom.is_empty() else bottom)
	mat.set_shader_parameter("side_tile", side_tile)
	mat.set_shader_parameter("top_tile", top_tile if top_tile > 0.0 else side_tile.x)
	mat.set_shader_parameter("bottom_tile", bottom_tile if bottom_tile > 0.0 else side_tile.x)
	var emission: Texture2D = _load(side + "_em.jpg")
	if emission != null:
		mat.set_shader_parameter("side_emission", emission)
	mat.set_shader_parameter("macro_noise", noise_texture())
	mat.set_shader_parameter("macro_strength", 0.12)
	return mat


## Odcienie (mnożniki albedo) ścian, góry i spodu materiału z `world_material`.
static func set_tints(mat: ShaderMaterial, side: Color, top: Color = Color.WHITE,
		bottom: Color = Color.WHITE) -> void:
	mat.set_shader_parameter("side_tint", side)
	mat.set_shader_parameter("top_tint", top)
	mat.set_shader_parameter("bottom_tint", bottom)


## Szum bez szwów (szarość 0..1) do łamania powtarzalności kafli.
static func noise_texture() -> Texture2D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = noise
	return _noise


static func _set_tile(mat: ShaderMaterial, prefix: String, name: String) -> void:
	var albedo: Texture2D = _load(name + ".jpg")
	if albedo == null:
		albedo = _load(name + ".png")
	if albedo != null:
		mat.set_shader_parameter(prefix + "_albedo", albedo)
	var normal: Texture2D = _load(name + "_n.jpg")
	if normal != null:
		mat.set_shader_parameter(prefix + "_normal", normal)


static func _load(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path] as Texture2D
	var full: String = ROOT + path
	var tex: Texture2D = null
	if ResourceLoader.exists(full):
		tex = load(full) as Texture2D
	_cache[path] = tex
	return tex
