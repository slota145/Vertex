class_name GameTextures
## Dostęp do tekstur z `assets/textures/` (przerabia je `tools/textures/process_textures.py`):
## ikony umiejętności i przedmiotów oraz kafle materiałów miasta (triplanarne we współrzędnych świata).

const ROOT := "res://assets/textures/"

static var _cache: Dictionary = {}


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


static func _load(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path] as Texture2D
	var full: String = ROOT + path
	var tex: Texture2D = null
	if ResourceLoader.exists(full):
		tex = load(full) as Texture2D
	_cache[path] = tex
	return tex
