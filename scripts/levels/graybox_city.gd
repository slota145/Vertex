class_name GrayboxCity
extends Node3D
## Szare miasto do testowania ruchu: siatka bloków (`CityBlock`) o zróżnicowanej wysokości. Wokół bazy
## pierścienie dachów „średniego poziomu” (koncepty A3, F1–F6): kilka dużych dachów scalonych nad ulicą,
## niższe przybudówki przyklejone do wysokich brył, wielopoziomowe dachy z modułami (`RoofModules`:
## nadbudówki, tarasy, billboardy…). Kładki są zawsze poziome (`RooftopKit.Style`: kratownica, korytarz,
## rury, most wiszący, wysięgnik); różnicę wysokości pokonują schody na niższym dachu, a gdy sąsiad jest
## dużo wyższy, kładka wchodzi drzwiami do jego wnętrza: pomieszczenia (`InteriorKit`) albo tunele na wylot.
## Baza oporu jest ukryta w budynku w środku miasta (`BaseKit`, koncepty G1–G3): jedyne wejście to kładka
## z sąsiedniego dachu do bramy. Wszystko generowane z ziarna. Geometria scalana przez `CityMeshBuilder`.
## Strażnicy patrolują dachy po `PatrolNetwork` (także przez kładki i schody) i walczą zza osłon,
## między budynkami patrolują drony. Wokół bazy jest strefa bez wrogów (`enemy_safe_radius`).

signal patrol_network_ready

const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")
const TURRET_SCENE: PackedScene = preload("res://scenes/enemies/turret.tscn")
const HOUND_SCENE: PackedScene = preload("res://scenes/enemies/hound.tscn")
const MECH_SCENE: PackedScene = preload("res://scenes/enemies/mech.tscn")
## Rodzaje skrzynek z łupem (id → dane) i wagi losowania na dachach, ulicy i we wnętrzach.
const CONTAINERS: Dictionary = {
	&"toolbox": preload("res://resources/containers/toolbox.tres"),
	&"supply_crate": preload("res://resources/containers/supply_crate.tres"),
	&"scavenger_bag": preload("res://resources/containers/scavenger_bag.tres"),
	&"med_cabinet": preload("res://resources/containers/med_cabinet.tres"),
	&"resistance_drop": preload("res://resources/containers/resistance_drop.tres"),
	&"ammo_crate": preload("res://resources/containers/ammo_crate.tres"),
	&"courier_case": preload("res://resources/containers/courier_case.tres"),
	&"floor_safe": preload("res://resources/containers/floor_safe.tres"),
	&"wall_safe": preload("res://resources/containers/wall_safe.tres"),
	&"vault": preload("res://resources/containers/vault.tres"),
	&"weapon_locker": preload("res://resources/containers/weapon_locker.tres"),
}
const ROOF_CONTAINERS: Dictionary = {&"supply_crate": 3, &"toolbox": 3, &"ammo_crate": 2, &"courier_case": 1,
		&"resistance_drop": 1}
const STREET_CONTAINERS: Dictionary = {&"scavenger_bag": 3, &"toolbox": 2, &"supply_crate": 1, &"resistance_drop": 1}
const INTERIOR_CONTAINERS: Dictionary = {&"supply_crate": 2, &"ammo_crate": 2, &"courier_case": 1, &"floor_safe": 2}
## Miejsca z planu posterunku → rodzaj skrzynki.
## Górne Miasto (bogatsze) i slumsy (tani łup).
const UPPER_CONTAINERS: Dictionary = {&"courier_case": 3, &"ammo_crate": 2, &"supply_crate": 2, &"floor_safe": 1}
const SLUM_CONTAINERS: Dictionary = {&"scavenger_bag": 4, &"toolbox": 2, &"supply_crate": 2, &"resistance_drop": 1}
const OUTPOST_CONTAINERS: Dictionary = {&"supply": &"supply_crate", &"safe": &"floor_safe", &"vault": &"vault",
		&"locker": &"weapon_locker", &"wall_safe": &"wall_safe", &"med_cabinet": &"med_cabinet"}
const NOTCH_STAIR_WIDTH: float = 2.4
## Największe cofnięcie budynku od brzegu miejsca komórki (m) wg rodzaju przerwy `StreetPlan.Gap`:
## od jezdni (linia zabudowy za chodnikiem), od zaułka, od podwórka.
const FOOTPRINT_INSET: Array[float] = [1.5, 0.6, 2.0]
## Kładka krótsza niż tyle (m, nad zaułkiem) zamiast mostu wiszącego (same pylony) jest kratownicą.
const SHORT_WALKWAY: float = 9.0

## Nazwa dzielnicy (HUD na starcie).
@export var district_name: String = "PUSTOSTANY"
@export var random_seed: int = 1337
@export var grid_size: int = 7
## Bok kwadratu budynku bazy (m); krok siatki komórek = `block_size` + `street_width`.
@export var block_size: float = 26.0
@export var street_width: float = 16.0
@export var min_height: float = 14.0
@export var max_height: float = 95.0
@export var tower_chance: float = 0.15
@export var tower_height: float = 160.0
@export var start_height: float = 30.0
@export var beam_chance: float = 0.45
@export_group("Streets")
## Kwartały (`StreetPlan`, mapa w bazie I6f): szansa na ulicę (albo ślepą uliczkę) w kwartale o boku
## 3 komórek i szansa, że przerwa w kwartale jest podwórkiem, a nie wąskim zaułkiem.
@export var street_chance: float = 0.55
@export var yard_chance: float = 0.3
@export_group("Mid level")
## Pierścienie wokół bazy (w komórkach) z dachami na zbliżonych wysokościach.
@export var mid_rings: int = 2
## Przesunięcia wysokości dachów względem `start_height` (m): pierwszy pierścień i dalsze.
@export var inner_tiers: PackedFloat32Array = PackedFloat32Array([-6.0, 0.0, 0.0, 6.0, 6.0, 12.0, 24.0])
@export var outer_tiers: PackedFloat32Array = PackedFloat32Array([-12.0, -6.0, 0.0, 0.0, 6.0, 6.0, 12.0, 20.0, 32.0, 45.0])
## Szansa, że dach średniego poziomu jest o stopień (±6 m) od już ustalonego sąsiada.
@export var neighbour_step_chance: float = 0.7
## Ile par sąsiednich komórek scalić w duże dachy (pierścienie 1..mid_rings+1).
@export var merge_count: int = 4
## Węzły (koncept „wieży z tarasami”): szansa, że komórka średniego poziomu stanie się wysoką wieżą
## z 2–3 skrzydłami na różnych wysokościach (najniższe na wysokości sąsiadów), połączonymi schodami.
@export var hub_chance: float = 0.45
## O ile wieża węzła jest wyższa od jego najniższego skrzydła (min, max).
@export var hub_tower_rise: Vector2 = Vector2(26.0, 50.0)
## Szansa na piętro (mniejszą bryłę ze schodami) na skrzydle węzła przy wieży.
@export var hub_tier_chance: float = 0.6
## Szansa, że skrzydło węzła dostaje wysokość pod dach sąsiada naprzeciwko (kładka dach–dach ze schodami).
@export var hub_wing_match_chance: float = 0.75
## Szansa na kładkę między węzłem a sąsiadem (zamiast zwykłej `walkway_chance_*`).
@export var hub_walkway_chance: float = 0.9
## Szansa na niższą przybudówkę przy bryle wyższej niż `annex_min_height` (poza węzłami).
@export var annex_chance: float = 0.45
@export var annex_min_height: float = 40.0
## Największa różnica wysokości pokonywana schodami na końcu kładki (dalej = kładka do drzwi wyższego budynku).
@export var stair_max_rise: float = 6.0
## Kształty dachów (koncept F6): szansa na koronę L/T/U z niższymi tarasami i na ścięte narożniki.
@export var notch_chance: float = 0.6
@export var chamfer_chance: float = 0.45
@export var walkway_max_roof: float = 80.0
@export var walkway_chance_mid: float = 0.65
@export var walkway_chance_outer: float = 0.2
## Kładki drzwi–drzwi między ścianami w połowie wysokości.
@export var bridge_chance: float = 0.12
@export_group("Interiors")
## Szansa, że wnętrze z jednymi drzwiami stanie się tunelem na wylot.
@export var tunnel_chance: float = 0.5
## Dodatkowe pomieszczenia z balkonem w wysokich budynkach (wejście z linki).
@export var extra_rooms: int = 6
@export var room_balcony_chance: float = 0.4
@export_group("Props")
@export var prop_chance: float = 0.45
@export var cantilever_chance: float = 0.3
## Ile dużych modułów (nadbudówki, tarasy…) na dachu: mały / średni / duży dach.
@export var modules_per_roof: Vector3i = Vector3i(1, 2, 3)
@export var crane_count: int = 2
@export_group("Enemies")
@export var guard_count: int = 4
## Strażnicy stają tylko na dachach niższych niż to (żeby było ich widać ze startu).
@export var guard_max_roof: float = 70.0
## Strażnicy pilnujący pomieszczeń w wieżach (patrolują swoje piętro, do walki wychodzą).
@export var interior_guard_count: int = 4
@export var turret_count: int = 0
## Wieżyczki i psy stoją dalej od bazy niż strażnicy (o tyle metrów za strefą bez wrogów).
@export var heavy_enemy_margin: float = 15.0
@export var turret_spacing: float = 35.0
@export var hound_packs: int = 2
@export var hound_pack_size: int = 2
@export var hound_pack_spacing: float = 45.0
## Ciężkie mechy pilnują największych dachów (każdy swojego), daleko od bazy i od siebie.
@export var mech_count: int = 2
@export var mech_spacing: float = 70.0
## Najmniejszy dach mecha (oba wymiary, m).
@export var mech_min_roof: float = 18.0
## Promień (poziomy, od środka bazy) strefy bez wrogów: nie ma tu strażników ani punktów ich patrolu.
@export var enemy_safe_radius: float = 55.0
## Kryjówki ruchu oporu w pomieszczeniach wież (najwyżej tyle, ile opisuje `ResistanceData`).
@export var safehouse_count: int = 4
@export var safehouse_spacing: float = 60.0
@export var drone_count: int = 3
@export var contract_max_roof: float = 100.0
## Strażnicy krążący poza posterunkami trzymają się tyle od siebie (m).
@export var guard_spacing: float = 30.0
@export_group("Outposts")
## Posterunki wrogów (J14) na dużych dachach: ziarno `random_seed + 1313`, między nimi jest spokojniej.
@export var outpost_count: int = 4
@export var outpost_spacing: float = 65.0
@export var outpost_min_distance: float = 75.0
@export var outpost_max_distance: float = 200.0
@export var outpost_data: OutpostData = preload("res://resources/enemies/outpost.tres")
@export_group("Upper City")
## Górne Miasto nad slumsami: strażnicy korporacji na placach, drony nad płytą (ziarno `random_seed + 1717`),
## skrzynki na placach i w slumsach (ziarno `random_seed + 1818`).
@export var upper_guard_count: int = 6
@export var upper_drone_count: int = 4
@export var upper_drone_height: Vector2 = Vector2(12.0, 18.0)
@export var upper_containers: int = 8
@export var slum_containers: int = 10
@export_group("Containers")
## Skrzynki z łupem (J15) poza posterunkami: na dachach, przy ścianach na ulicy, w pomieszczeniach.
## Ziarno `random_seed + 1414`.
@export var roof_containers: int = 10
@export var street_containers: int = 8
@export var interior_containers: int = 6
## Drony patrolują pierścień wokół startu (odległość w poziomie).
@export var drone_min_distance: float = 60.0
@export var drone_max_distance: float = 120.0
@export var drone_min_height: float = 35.0
@export var drone_max_height: float = 60.0

## Kładki: {"from": blok, "to": blok, "start": Vector3, "end": Vector3, "kind": "roof"/"door",
## "from_box": AABB, "to_box": AABB} — `start` leży na `from_box` (dach albo bryła z drzwiami), `end` na `to_box`.
var walkways: Array[Dictionary] = []
## Sieć patrolowa strażników; null do pierwszych klatek fizyki (potem `patrol_network_ready`).
var patrol_network: PatrolNetwork

var _rng := RandomNumberGenerator.new()
## Materiały miasta (fasady, beton, stal, wnętrza, naklejki).
var _style: CityStyle
var _cyan: StandardMaterial3D
var _orange: StandardMaterial3D
var _blocks: Array[CityBlock] = []
## Komórka siatki (i * grid_size + j) -> indeks bloku.
var _cell_block: Array[int] = []
var _base_block: int = -1
## Wysokości dachów pierścieni średniego poziomu: komórka -> wysokość.
var _mid_heights: Dictionary = {}
var _builder := CityMeshBuilder.new()
## Kwartały: jezdnie, zaułki i podwórka między komórkami (miejsce na budynki = `cell_rect`).
var _streets: StreetPlan
var _roads: RoadKit
var _kit: RooftopKit
var _interiors: InteriorKit
var _modules: RoofModules
var _facades: FacadeKit
var _base_kit: BaseKit
var _outpost_kit: OutpostKit
## Plan całej mapy (dzielnice, wiadukty, tor), wiadukty i bazar pod nimi, makiety dzielnic, pociąg.
var _world: WorldPlan
var _viaducts: ViaductKit
var _districts: DistrictKit
var train: Train
## Górne Miasto nad slumsami (`UpperCityPlan`, ziarno `random_seed + 1616`), jego geometria i slumsy pod płytą.
var _upper: UpperCityPlan
var _upper_kit: UpperCityKit
var _slum_kit: SlumKit
var _slum_fog: ShaderMaterial
## Windy towarowe między slumsami a płytą Górnego Miasta.
var lifts: Array[Lift] = []
## Krawędź bryły bazy z bramą i blok, z którego dachu prowadzi do niej kładka.
var _gate_edge: int = RooftopKit.Edge.MIN_Z
var _gate_block: int = -1
var _shape_rng := RandomNumberGenerator.new()
var _style_rng := RandomNumberGenerator.new()
var _hub_rng := RandomNumberGenerator.new()
var _match_rng := RandomNumberGenerator.new()
## Piętra zajęte przez kryjówki (bez strażników we wnętrzu).
var _safehouse_floors: Array[InteriorFloor] = []
## Indeksy bloków z posterunkiem na dachu bryły i plany wystroju (`OutpostKit.build` + "block").
var _outpost_blocks: Array[int] = []
var _outpost_plans: Array[Dictionary] = []
## Wolne miejsca przy ścianach na ulicy (`StreetKit.empty_spots`) na skrzynki z łupem.
var _street_spots: Array[Transform3D] = []
var _container_rng := RandomNumberGenerator.new()

@onready var player: Player = %Player


func _ready() -> void:
	_rng.seed = random_seed
	_create_materials()
	_create_environment()
	# Osobne ziarna dla rekwizytów i wnętrz, żeby nie przesuwały układu budynków.
	var kit_rng := RandomNumberGenerator.new()
	kit_rng.seed = random_seed + 202
	_kit = RooftopKit.new(_builder, kit_rng, _style)
	var interior_rng := RandomNumberGenerator.new()
	interior_rng.seed = random_seed + 303
	_interiors = InteriorKit.new(_builder, interior_rng, _style)
	_modules = RoofModules.new(_kit)
	_facades = FacadeKit.new(_builder, _style)
	_outpost_kit = OutpostKit.new(_kit)
	_plan_streets()
	_world = WorldPlan.new(_streets.line_pos(grid_size))
	_build_ground()
	_build_world()
	_build_upper_city()
	_plan_blocks()
	_build_walkways()
	_build_connections()
	_finish_floors()
	_build_blocks()
	_plan_outposts()
	_build_roofs()
	_dress_streets()
	_builder.build(self)
	_spawn_train()
	_spawn_lifts()
	_create_base()
	_spawn_guards()
	_spawn_turrets()
	_spawn_drones()
	_container_rng.seed = random_seed + 1414
	_place_roof_containers()
	_place_street_containers()
	_place_upper_containers()
	add_to_group("city")
	_setup_patrols()


## Wszystkie dachy (bryły, tarasy w wycięciach i przybudówki) poza bazą: prostokąty na pewno pod nogami.
func get_roofs(max_top: float = INF) -> Array[AABB]:
	var roofs: Array[AABB] = []
	for area: RoofArea in _roof_areas(max_top):
		roofs.append(area.walk)
	return roofs


## Układ kwartałów: jezdnie, zaułki i podwórka między komórkami siatki.
func get_world_plan() -> WorldPlan:
	return _world


## Id dzielnicy w punkcie (`WorldPlan.district_at`).
func get_district_at(pos: Vector3) -> StringName:
	return _world.district_at(pos)


func get_street_plan() -> StreetPlan:
	return _streets


## Plan Górnego Miasta i slumsów pod nim (komórki, filary, windy, kładki).
func get_upper_city() -> UpperCityPlan:
	return _upper


## Geometria Górnego Miasta (miejsca na skrzynki, place).
func get_upper_kit() -> UpperCityKit:
	return _upper_kit


## Zabudowa slumsów pod płytą (liczba miejsc, wolne miejsca).
func get_slum_kit() -> SlumKit:
	return _slum_kit


## Środek dachu budynku z bazą (punkt obserwacyjny; testy linek).
func get_base_roof_point() -> Vector3:
	var roof: AABB = _blocks[_base_block].mass
	return Vector3(roof.get_center().x, roof.end.y, roof.get_center().z)


func _roof_areas(max_top: float = INF) -> Array[RoofArea]:
	var areas: Array[RoofArea] = []
	for index: int in _blocks.size():
		if index == _base_block:
			continue
		var block: CityBlock = _blocks[index]
		if block.mass.end.y <= max_top:
			areas.append(block.area())
		for k: int in block.notches.size():
			if block.crown_floor <= max_top:
				areas.append(block.notch_area(k))
		for wing: BuildingWing in block.wings:
			if wing.top() <= max_top:
				areas.append(wing.area())
	return areas


func _create_materials() -> void:
	_style = CityStyle.new()
	_cyan = _emissive_material(Color(0.2, 0.9, 1.0))
	_orange = _emissive_material(Color(1.0, 0.5, 0.15))


func _emissive_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	return mat


func _create_environment() -> void:
	var sky := Sky.new()
	var panorama: Texture2D = GameTextures.get_texture("sky/panorama_golden.jpg")
	if panorama != null:
		# Panorama złotej godziny (I10a): słońce nisko na kierunku ~(0,95, 0, 0,31), światło pada z tej strony.
		var pano_mat := PanoramaSkyMaterial.new()
		pano_mat.panorama = panorama
		sky.sky_material = pano_mat
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.32, 0.42, 0.58)
		sky_mat.sky_horizon_color = Color(0.85, 0.72, 0.58)
		sky_mat.ground_horizon_color = Color(0.6, 0.55, 0.5)
		sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.22)
		sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Otoczenie: niebo złotej godziny zmieszane z chłodnym kolorem — cienie szaroniebieskie, nie beżowe (A3).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.55, 0.62, 0.74)
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	# Mgła: dal zlewa się z niebem (perspektywa powietrzna, jaśniej pod słońce). Bez mgły wysokościowej:
	# w Godocie zależy tylko od wysokości, więc zamgliłaby też broń w dłoni na ulicy. „Morze mgły” nisko
	# nad ulicami robi na PC objętość `StreetFog` (gęstnieje z odległością).
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.62, 0.66)
	env.fog_density = 0.0032
	env.fog_aerial_perspective = 0.45
	env.fog_sun_scatter = 0.3
	env.fog_sky_affect = 0.3
	var forward_plus: bool = RenderingServer.get_current_rendering_method() == "forward_plus"
	if forward_plus:
		# SSAO jest tylko w Forward+ (PC): cienie kontaktowe w narożnikach, pod rekwizytami i we wnętrzach.
		env.ssao_enabled = true
		env.ssao_radius = 1.6
		env.ssao_intensity = 1.8
		env.ssao_light_affect = 0.1
		_add_volumetric_fog(env)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.14
	env.adjustment_saturation = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Słońce niżej i cieplej niż w południe: długie cienie między blokami, złote lica od strony panoramy.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-27.0, 72.0, 0.0)
	sun.light_color = Color(1.0, 0.84, 0.64)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	sun.light_volumetric_fog_energy = 1.6
	add_child(sun)


## Mgła wolumetryczna (tylko Forward+, koncept A3): snopy słońca między budynkami (cienie słońca w mgle,
## rozpraszanie do przodu) i kłęby mgły nisko nad ulicami (`FogVolume` z shaderem `city_fog`).
## Zasięg `volumetric_fog_length` od kamery; dalej działa zwykła mgła (i na telefonie tylko ona).
func _add_volumetric_fog(env: Environment) -> void:
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.004
	env.volumetric_fog_albedo = Color(0.9, 0.86, 0.8)
	env.volumetric_fog_anisotropy = 0.62
	env.volumetric_fog_length = 140.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_sky_affect = 0.0
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = random_seed
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	var texture := NoiseTexture3D.new()
	texture.width = 48
	texture.height = 48
	texture.depth = 48
	texture.seamless = true
	texture.normalize = true
	texture.noise = noise
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/city_fog.gdshader") as Shader
	mat.set_shader_parameter("noise_texture", texture)
	mat.set_shader_parameter("density", 0.03)
	mat.set_shader_parameter("top_height", 48.0)
	var volume := FogVolume.new()
	volume.name = "StreetFog"
	var extent: float = grid_size * (block_size + street_width) + 60.0
	volume.size = Vector3(extent, 70.0, extent)
	volume.position = Vector3(0.0, 30.0, 0.0)
	volume.material = mat
	add_child(volume)


## Kwartały (osobne ziarno, nie zużywa losowań układu bloków): aleje, ulice, zaułki i podwórka.
func _plan_streets() -> void:
	var mid: int = grid_size / 2
	_streets = StreetPlan.new(grid_size, block_size + street_width)
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1212
	_streets.plan(rng, Vector2i(mid, mid), street_chance, yard_chance)


## Asfalt jezdni z oznakowaniem, płyty kwartałów z chodnikami, latarnie (`RoadKit`).
func _build_ground() -> void:
	_roads = RoadKit.new(_builder, _style)
	_roads.build(_streets, WorldPlan.HALF * 2.0)


## Wiadukt drogowy i kolejowy (`ViaductKit`) i makiety dzielnic wokół Pustostanów (`DistrictKit`,
## ziarno `random_seed + 1515`).
func _build_world() -> void:
	_viaducts = ViaductKit.new(_builder, _style, _world)
	_viaducts.set_ring_piers(_streets)
	_viaducts.build_road()
	_viaducts.build_rail()
	_districts = DistrictKit.new(_builder, _style, _world)
	_districts.blockers = _viaducts.footprints
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1515
	_districts.build(rng)


## Górne Miasto i slumsy pod nim (GDD, koncepty J2–J4): plan komórek (ziarno `random_seed + 1616`), płyta
## z ulicami, wieżami, placami i dziurami (`UpperCityKit`), budy w alejkach pod płytą (`SlumKit`), cień
## pod płytą (`_add_slum_shade`). Światła tylko w Forward+.
func _build_upper_city() -> void:
	_upper = UpperCityPlan.new(_world)
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1616
	_upper.plan(rng)
	var forward_plus: bool = RenderingServer.get_current_rendering_method() == "forward_plus"
	_upper_kit = UpperCityKit.new(_builder, _style, _upper, _light_node("UpperLights") if forward_plus else null)
	_upper_kit.build()
	_slum_kit = SlumKit.new(_builder, _style, _upper, _viaducts.footprints,
			_light_node("SlumLights") if forward_plus else null)
	_slum_kit.build()
	_add_slum_shade(forward_plus)


func _light_node(node_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	add_child(node)
	return node


## Pod płytą jest ciemniej niż pod gołym niebem: sonda odbić na każdy prostokąt płyty podmienia światło
## otoczenia na ciemne i nie odbija nieba (`interior`). W Forward+ dodatkowo mgła pod płytą (smugi światła
## z dziur i spod krawędzi).
func _add_slum_shade(forward_plus: bool) -> void:
	var top: float = WorldPlan.UPPER_DECK - 0.8
	var bottom: float = -3.0
	for rect: Rect2 in _upper.slab_rects():
		var probe := ReflectionProbe.new()
		probe.name = "SlumShade"
		probe.size = Vector3(rect.size.x + 6.0, top - bottom, rect.size.y + 6.0)
		probe.position = Vector3(rect.get_center().x, (top + bottom) * 0.5, rect.get_center().y)
		probe.interior = true
		probe.blend_distance = 1.5
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(0.5, 0.5, 0.56)
		probe.ambient_color_energy = 0.32
		probe.intensity = 0.35
		probe.max_distance = 90.0
		# Odbicia z alejki pod płytą (nie z wnętrza wieży ani spod dziury).
		probe.origin_offset = _shade_origin(rect) - probe.position
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		add_child(probe)
		if not forward_plus:
			continue
		var fog := FogVolume.new()
		fog.name = "SlumFog"
		fog.size = Vector3(rect.size.x, WorldPlan.UPPER_DECK - UpperCityPlan.THICKNESS, rect.size.y)
		fog.position = Vector3(rect.get_center().x, fog.size.y * 0.5, rect.get_center().y)
		fog.material = _slum_fog_material()
		add_child(fog)


## Punkt w alejce pod płytą (w połowie odcinka między komórkami bez dziur) najbliżej środka prostokąta.
func _shade_origin(rect: Rect2) -> Vector3:
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var best := Vector3(center.x, 12.0, center.z)
	var best_distance: float = INF
	for segment: Dictionary in _upper.segments:
		var before: int = segment["before"] as int
		var after: int = segment["after"] as int
		if before < 0 or after < 0:
			continue
		if _upper.cells[before]["kind"] == UpperCityPlan.Kind.HOLE or _upper.cells[after]["kind"] == UpperCityPlan.Kind.HOLE:
			continue
		var mid: Vector2 = ((segment["a"] as Vector2) + (segment["b"] as Vector2)) * 0.5
		var p := Vector3(mid.x, 12.0, mid.y)
		var distance: float = Vector2(p.x - center.x, p.z - center.z).length()
		if rect.has_point(mid) and distance < best_distance:
			best_distance = distance
			best = p
	return best



func _slum_fog_material() -> ShaderMaterial:
	if _slum_fog != null:
		return _slum_fog
	var street_fog := get_node_or_null("StreetFog") as FogVolume
	_slum_fog = (street_fog.material as ShaderMaterial).duplicate() as ShaderMaterial if street_fog != null \
			else ShaderMaterial.new()
	_slum_fog.set_shader_parameter("density", 0.022)
	_slum_fog.set_shader_parameter("floor_height", 3.0)
	_slum_fog.set_shader_parameter("top_height", WorldPlan.UPPER_DECK)
	_slum_fog.set_shader_parameter("clump_low", 0.25)
	_slum_fog.set_shader_parameter("albedo", Color(0.78, 0.72, 0.64))
	return _slum_fog


## Kabiny wind z planu (co druga startuje na górze).
func _spawn_lifts() -> void:
	for k: int in _upper.lifts.size():
		var plan: Dictionary = _upper.lifts[k]
		var lift := Lift.new()
		lift.name = "Lift%d" % k
		lift.setup(plan["foot"] as Vector3, plan["top"] as float, plan["exit"] as Vector3, _style, k % 2 == 1)
		add_child(lift)
		lifts.append(lift)


func _spawn_train() -> void:
	train = Train.new()
	train.name = "Train"
	add_child(train)
	var track: PackedVector3Array = ViaductKit.track_points(_world.rail_points())
	for k: int in track.size():
		track[k] += Vector3.UP * ViaductKit.RAIL_TOP
	train.setup(track, _style)


# --- plan bloków ----------------------------------------------------------------------------------

## Bloki: baza (pełna komórka, hala na wysokości `start_height`) i dach przed jej bramą, scalone pary
## komórek (duże dachy), pojedyncze komórki, przybudówki.
func _plan_blocks() -> void:
	var mid: int = grid_size / 2
	var base_cell := Vector2i(mid, mid)
	var gate_cell := Vector2i(mid, mid - 1)
	_cell_block.resize(grid_size * grid_size)
	_cell_block.fill(-1)
	_plan_heights(gate_cell)
	_base_block = _new_block([base_cell], BaseKit.roof_height(start_height), true)
	_gate_block = _new_block([gate_cell], start_height)
	_hub_rng.seed = random_seed + 505
	_match_rng.seed = random_seed + 606
	var merges_left: int = merge_count
	var attempts: int = 0
	while merges_left > 0 and attempts < 200:
		attempts += 1
		var cell := Vector2i(_rng.randi_range(0, grid_size - 1), _rng.randi_range(0, grid_size - 1))
		var other: Vector2i = cell + (Vector2i(1, 0) if _rng.randf() < 0.5 else Vector2i(0, 1))
		if other.x >= grid_size or other.y >= grid_size:
			continue
		var ring: int = mini(_ring(cell), _ring(other))
		if ring < 1 or maxi(_ring(cell), _ring(other)) > mid_rings + 1:
			continue
		if _cell_block[_cell_index(cell)] >= 0 or _cell_block[_cell_index(other)] >= 0:
			continue
		# Duży budynek tylko w kwartale: zabudowuje zaułek, nie jezdnię ani podwórko.
		var shared_edge: int = RooftopKit.Edge.MAX_X if other.x != cell.x else RooftopKit.Edge.MAX_Z
		if _streets.edge_gap(cell, shared_edge) != StreetPlan.Gap.ALLEY:
			continue
		_new_block([cell, other], _cell_height(cell))
		merges_left -= 1
	for i: int in grid_size:
		for j: int in grid_size:
			var cell := Vector2i(i, j)
			if _cell_block[_cell_index(cell)] >= 0:
				continue
			if _mid_heights.has(cell) and _ring(cell) >= 1 and _hub_rng.randf() < hub_chance:
				_plan_hub(_blocks[_new_block([cell], _cell_height(cell), true)])
				continue
			_maybe_annex(_blocks[_new_block([cell], _cell_height(cell))])
	# Osobne ziarno, żeby kształty nie przesuwały reszty losowań.
	_shape_rng.seed = random_seed + 404
	for index: int in _blocks.size():
		if index != _base_block and index != _gate_block:
			_shape_block(_blocks[index])


func _ring(cell: Vector2i) -> int:
	var mid: int = grid_size / 2
	return maxi(absi(cell.x - mid), absi(cell.y - mid))


## Wysokości dachów średniego poziomu: od bazy na zewnątrz, zwykle o stopień (±6 m) od sąsiada, żeby
## dało się przejść kładkami ze schodami; czasem dowolny poziom z `inner_tiers`/`outer_tiers` (wejście drzwiami).
func _plan_heights(gate_cell: Vector2i) -> void:
	_mid_heights.clear()
	_mid_heights[gate_cell] = start_height
	for ring: int in range(1, mid_rings + 1):
		var cells: Array[Vector2i] = []
		for i: int in grid_size:
			for j: int in grid_size:
				if _ring(Vector2i(i, j)) == ring and not _mid_heights.has(Vector2i(i, j)):
					cells.append(Vector2i(i, j))
		for k: int in range(cells.size() - 1, 0, -1):
			var swap: int = _rng.randi() % (k + 1)
			var tmp: Vector2i = cells[k]
			cells[k] = cells[swap]
			cells[swap] = tmp
		var tiers: PackedFloat32Array = inner_tiers if ring == 1 else outer_tiers
		for cell: Vector2i in cells:
			var near: Array[float] = []
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _mid_heights.has(cell + step):
					near.append(_mid_heights[cell + step] as float)
			var height: float = start_height + tiers[_rng.randi() % tiers.size()]
			if not near.is_empty() and _rng.randf() < neighbour_step_chance:
				height = near[_rng.randi() % near.size()] + [-6.0, 0.0, 6.0][_rng.randi() % 3]
			_mid_heights[cell] = clampf(height, start_height - 12.0, start_height + 45.0)


func _cell_height(cell: Vector2i) -> float:
	if _mid_heights.has(cell):
		return _mid_heights[cell] as float
	if _rng.randf() < tower_chance:
		return tower_height * _rng.randf_range(0.8, 1.1)
	return _rng.randf_range(min_height, max_height)


## Blok na komórkach `cells` (1 albo 2 sąsiednie): obrys z `_footprint`, baza = kwadrat `block_size`.
## `full` = całe miejsce komórki (węzły), inaczej losowo cofnięte od brzegów.
func _new_block(cells: Array[Vector2i], height: float, full: bool = false) -> int:
	var block := CityBlock.new()
	block.cells = cells
	var rect: Rect2 = _base_footprint(cells[0]) if cells[0] == Vector2i(grid_size / 2, grid_size / 2) \
			else _footprint(cells, full)
	block.mass = AABB(Vector3(rect.position.x, 0.0, rect.position.y), Vector3(rect.size.x, height, rect.size.y))
	# Dawny losowy materiał bloku: losowanie zostaje, żeby nie przesunąć układu miasta (fasady: `_style_blocks`).
	_rng.randi()
	_blocks.append(block)
	var index: int = _blocks.size() - 1
	for cell: Vector2i in cells:
		_cell_block[_cell_index(cell)] = index
	return index


## Obrys (xz) bloku w kwartale: miejsce komórki (`StreetPlan.cell_rect`) cofnięte z każdej strony o losowe
## 0..`FOOTPRINT_INSET` wg rodzaju przerwy (od jezdni stoi przy linii zabudowy, w zaułek prawie dochodzi).
## Para komórek: suma wzdłuż scalenia (budynek zabudowuje zaułek), w poprzek część wspólna (nie wchodzi
## w jezdnię ślepej uliczki ani w podwórko przy jednej z komórek).
func _footprint(cells: Array[Vector2i], full: bool) -> Rect2:
	var rects: Array[Rect2] = []
	for cell: Vector2i in cells:
		var rect: Rect2 = _streets.cell_rect(cell)
		var inset: Array[float] = []
		for edge: int in 4:
			inset.append(0.0 if full else _rng.randf_range(0.0, FOOTPRINT_INSET[_streets.edge_gap(cell, edge)]))
		rects.append(Rect2(rect.position.x + inset[0], rect.position.y + inset[2],
				rect.size.x - inset[0] - inset[1], rect.size.y - inset[2] - inset[3]))
	var lo := Vector2(rects[0].position)
	var hi := Vector2(rects[0].end)
	var along_x: bool = cells.size() > 1 and cells[1].x != cells[0].x
	for rect: Rect2 in rects:
		if along_x:
			lo = Vector2(minf(lo.x, rect.position.x), maxf(lo.y, rect.position.y))
			hi = Vector2(maxf(hi.x, rect.end.x), minf(hi.y, rect.end.y))
		else:
			lo = Vector2(maxf(lo.x, rect.position.x), minf(lo.y, rect.position.y))
			hi = Vector2(minf(hi.x, rect.end.x), maxf(hi.y, rect.end.y))
	return Rect2(lo, hi - lo)


## Budynek bazy: kwadrat `block_size` (hala `BaseKit`) jak najbliżej środka komórki, w jej miejscu
## (boki bazy nie dostają ulic ani podwórek, więc miejsce ma co najmniej 29 m).
func _base_footprint(cell: Vector2i) -> Rect2:
	var rect: Rect2 = _streets.cell_rect(cell)
	var half: float = block_size * 0.5
	var center: Vector3 = _cell_center(cell.x, cell.y)
	var x: float = clampf(center.x, rect.position.x + half, rect.end.x - half)
	var z: float = clampf(center.z, rect.position.y + half, rect.end.y - half)
	return Rect2(x - half, z - half, block_size, block_size)


## Niższe skrzydło na jednej krawędzi wysokiej bryły; z jego dachu drzwi prowadzą do wnętrza bryły.
func _maybe_annex(block: CityBlock) -> void:
	if block.mass.size.y < annex_min_height or _rng.randf() >= annex_chance:
		return
	var edge: int = _rng.randi() % 4
	var mass: AABB = block.mass
	var annex: AABB = mass
	var along_x: bool = edge <= RooftopKit.Edge.MAX_X
	var depth: float = (mass.size.x if along_x else mass.size.z) * _rng.randf_range(0.35, 0.45)
	match edge:
		RooftopKit.Edge.MIN_X:
			annex.size.x = depth
			mass.position.x += depth
			mass.size.x -= depth
		RooftopKit.Edge.MAX_X:
			annex.position.x = mass.end.x - depth
			annex.size.x = depth
			mass.size.x -= depth
		RooftopKit.Edge.MIN_Z:
			annex.size.z = depth
			mass.position.z += depth
			mass.size.z -= depth
		_:
			annex.position.z = mass.end.z - depth
			annex.size.z = depth
			mass.size.z -= depth
	annex.size.y = maxf(10.0, mass.size.y - _rng.randf_range(12.0, 24.0))
	block.mass = mass
	block.wings.append(BuildingWing.new(annex, edge))
	# Drzwi z dachu przybudówki do bryły.
	var span: Vector2 = CityBlock.edge_range(mass, edge)
	var door_center: float = (span.x + span.y) * 0.5
	block.get_floor(annex.end.y).add_door(edge, door_center)
	block.wings[0].area().reserve(RoofArea.rect_inward(CityBlock.edge_point(annex, edge ^ 1, door_center, annex.end.y),
			CityBlock.outward(edge), 3.0, InteriorFloor.DOOR_WIDTH + 1.0))


# --- węzły ----------------------------------------------------------------------------------------

## Węzeł: wieża w narożniku albo przy krawędzi komórki, reszta obrysu podzielona na 1–4 skrzydła na różnych
## wysokościach. Najniższe skrzydło ma wysokość komórki (kładki do sąsiadów), sąsiednie skrzydła różnią się
## o 3–6 m (schody) albo więcej (drzwi do wieży). Na skrzydłach przy wieży stoją piętra ze schodami,
## z dachów skrzydeł i pięter drzwi prowadzą do wieży (pomieszczenia i tunele na wylot), wyżej balkony.
func _plan_hub(block: CityBlock) -> void:
	var rng: RandomNumberGenerator = _hub_rng
	var foot: AABB = block.mass
	var base_h: float = foot.size.y
	var tower_h: float = clampf(base_h + rng.randf_range(hub_tower_rise.x, hub_tower_rise.y), 50.0, 100.0)
	var corner: Vector2 = CityBlock.CORNERS[rng.randi() % 4]
	var side: bool = rng.randf() < 0.35
	var tw: float = foot.size.x * rng.randf_range(0.5, 0.6)
	var td: float = foot.size.z * rng.randf_range(0.5, 0.6)
	if side:
		if rng.randf() < 0.5:
			tw = foot.size.x
		else:
			td = foot.size.z
	var tower := AABB(Vector3(foot.position.x if corner.x < 0.0 else foot.end.x - tw, 0.0,
			foot.position.z if corner.y < 0.0 else foot.end.z - td), Vector3(tw, tower_h, td))
	# Pasy obrysu poza wieżą: wzdłuż x (obok wieży) i wzdłuż z (przed nią); narożnik do jednego z nich.
	var rest_x := Vector2(foot.position.x, tower.position.x) if corner.x > 0.0 else Vector2(tower.end.x, foot.end.x)
	var rest_z := Vector2(foot.position.z, tower.position.z) if corner.y > 0.0 else Vector2(tower.end.z, foot.end.z)
	var tower_x := Vector2(tower.position.x, tower.end.x)
	var tower_z := Vector2(tower.position.z, tower.end.z)
	var corner_to_x: bool = rng.randf() < 0.5
	var pieces: Array[AABB] = []
	if rest_x.y - rest_x.x > 1.0:
		var z_range: Vector2 = Vector2(foot.position.z, foot.end.z) if corner_to_x or rest_z.y - rest_z.x < 1.0 else tower_z
		pieces.append(_rect(rest_x, z_range))
	if rest_z.y - rest_z.x > 1.0:
		var x_range: Vector2 = tower_x if corner_to_x and rest_x.y - rest_x.x > 1.0 else Vector2(foot.position.x, foot.end.x)
		pieces.append(_rect(x_range, rest_z))
	# Długie pasy czasem dzielimy na dwa tarasy na różnych wysokościach.
	var split: Array[AABB] = []
	for piece: AABB in pieces:
		var long_x: bool = piece.size.x >= piece.size.z
		var length: float = piece.size.x if long_x else piece.size.z
		if length < 18.0 or rng.randf() > 0.5:
			split.append(piece)
			continue
		var cut: float = length * rng.randf_range(0.4, 0.6)
		var first: AABB = piece
		var second: AABB = piece
		if long_x:
			first.size.x = cut
			second.position.x += cut
			second.size.x -= cut
		else:
			first.size.z = cut
			second.position.z += cut
			second.size.z -= cut
		split.append_array([first, second])
	block.mass = tower
	# Skrzydła przy wieży najpierw (największe = poziom sąsiadów), potem reszta.
	split.sort_custom(func(a: AABB, b: AABB) -> bool:
		var ta: bool = _touch_edge(tower, a) >= 0
		var tb: bool = _touch_edge(tower, b) >= 0
		if ta != tb:
			return ta
		return a.size.x * a.size.z > b.size.x * b.size.z)
	var heights: Array[float] = []
	for k: int in split.size():
		var h: float = base_h
		if k > 0:
			var near: float = NAN
			for j: int in k:
				if _touch_edge(split[j], split[k]) >= 0:
					near = heights[j]
			var touches_tower: bool = _touch_edge(tower, split[k]) >= 0
			var matched: float = _wing_height_for_neighbours(block, foot, split[k], near)
			if not is_nan(matched):
				h = matched
			elif not is_nan(near) and (rng.randf() < 0.7 or not touches_tower):
				h = near + [-6.0, -4.5, -3.0, 3.0, 4.5, 6.0][rng.randi() % 6]
			else:
				h = base_h + rng.randf_range(7.5, 14.0)
		heights.append(clampf(h, 10.0, tower_h - 10.0))
	for k: int in split.size():
		var box: AABB = split[k]
		box.size.y = heights[k]
		block.wings.append(BuildingWing.new(box, _touch_edge(tower, box)))
	# Piętra na skrzydłach przy wieży (zanim powstaną strefy dachów).
	var ground: int = block.wings.size()
	for k: int in ground:
		if block.wings[k].tower_edge >= 0 and rng.randf() < hub_tier_chance:
			_plan_tier(block, k)
	# Drzwi do wieży: najpierw z pięter (wyżej), potem ze skrzydeł.
	for k: int in range(block.wings.size() - 1, -1, -1):
		_plan_wing_door(block, k)
	# Schody między stykającymi się skrzydłami o różnicy 2,4–6 m.
	for i: int in ground:
		for j: int in range(i + 1, ground):
			var upper: int = i if heights[i] > heights[j] else j
			var lower: int = j if upper == i else i
			var rise: float = block.wings[upper].top() - block.wings[lower].top()
			if rise > 2.4 and rise <= stair_max_rise + 0.01:
				_plan_wing_stairs(block, upper, lower)
	# Balkony wyżej na wieży (wejście z linki), nad najwyższym skrzydłem.
	var highest: float = 0.0
	for wing: BuildingWing in block.wings:
		highest = maxf(highest, wing.top())
	for attempt: int in 2:
		var level: float = block.fit_floor_y(highest + rng.randf_range(6.0, 18.0) + attempt * 9.0)
		var edge: int = rng.randi() % 4
		var span: Vector2 = block.wall_range(edge)
		var center: float = (span.x + span.y) * 0.5
		if not is_nan(level) and not _door_blocked(block, level, edge, center):
			block.get_floor(level).add_door(edge, center, true)


## Wysokość skrzydła `piece` dopasowana do dachu sąsiedniej komórki, na którą wychodzi (różnica ≤ 6 m, czyli
## kładka ze schodami), i w zasięgu schodów od skrzydła obok (`near`); NAN = brak dopasowania.
func _wing_height_for_neighbours(block: CityBlock, foot: AABB, piece: AABB, near: float) -> float:
	var rng: RandomNumberGenerator = _match_rng
	if rng.randf() > hub_wing_match_chance:
		return NAN
	var steps: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	var candidates: Array[float] = []
	for edge: int in 4:
		# Tylko krawędzie skrzydła leżące na obrysie bloku (od strony ulicy).
		if CityBlock.edge_point(piece, edge, 0.0, 0.0).distance_to(CityBlock.edge_point(foot, edge, 0.0, 0.0)) > 0.01:
			continue
		var cell: Vector2i = block.cells[0] + steps[edge]
		if not _mid_heights.has(cell):
			continue
		var other: float = _mid_heights[cell] as float
		for offset: float in [0.0, -3.0, 3.0, -4.5, 4.5, -6.0, 6.0]:
			var h: float = other + offset
			if is_nan(near) or (absf(h - near) > 2.4 and absf(h - near) <= stair_max_rise):
				candidates.append(h)
	if candidates.is_empty():
		return NAN
	return candidates[rng.randi() % candidates.size()]


func _rect(xs: Vector2, zs: Vector2) -> AABB:
	return AABB(Vector3(xs.x, 0.0, zs.x), Vector3(xs.y - xs.x, 0.0, zs.y - zs.x))


## Krawędź `a`, którą `a` styka się z `b` na odcinku dłuższym niż 3 m; -1 = nie stykają się.
func _touch_edge(a: AABB, b: AABB) -> int:
	for edge: int in 4:
		var line_a: Vector3 = CityBlock.edge_point(a, edge, 0.0, 0.0)
		var line_b: Vector3 = CityBlock.edge_point(b, edge ^ 1, 0.0, 0.0)
		if line_a.distance_to(line_b) > 0.01:
			continue
		var span_a: Vector2 = CityBlock.edge_range(a, edge)
		var span_b: Vector2 = CityBlock.edge_range(b, edge ^ 1)
		if minf(span_a.y, span_b.y) - maxf(span_a.x, span_b.x) > 3.0:
			return edge
	return -1


## Piętro na skrzydle `index`: bryła przy wieży o 3–6 m wyższa, ze schodami w dół na dach skrzydła.
func _plan_tier(block: CityBlock, index: int) -> void:
	var rng: RandomNumberGenerator = _hub_rng
	var wing: BuildingWing = block.wings[index]
	var edge: int = wing.tower_edge
	var contact: Vector2 = _contact(block.mass, wing.box, edge)
	var length: float = contact.y - contact.x
	var depth_total: float = wing.box.size.x if edge <= RooftopKit.Edge.MAX_X else wing.box.size.z
	if length < 9.0:
		return
	var along: float = length * rng.randf_range(0.45, 0.6)
	var depth: float = minf(depth_total * rng.randf_range(0.4, 0.55), depth_total - 5.0)
	if depth < 4.0:
		return
	var at_low: bool = rng.randf() < 0.5
	var from: float = contact.x if at_low else contact.y - along
	# Prostokąt piętra: od ściany wieży w głąb skrzydła.
	var away: Vector3 = CityBlock.outward(edge)
	var face: Vector3 = CityBlock.edge_point(block.mass, edge, from, wing.top())
	var far: Vector3 = face + away * depth + Vector3(along, 0.0, along) * Vector3(absf(away.z), 0.0, absf(away.x))
	var lo := Vector3(minf(face.x, far.x), wing.top(), minf(face.z, far.z))
	var hi := Vector3(maxf(face.x, far.x), 0.0, maxf(face.z, far.z))
	for rise: float in [6.0, 4.5, 3.0]:
		if rise > stair_max_rise:
			continue
		var run: float = RooftopKit.stairs_run(rise) + 1.0
		if depth_total - depth < run:
			continue
		var tier := AABB(lo, Vector3(hi.x - lo.x, rise, hi.z - lo.z))
		block.wings.append(BuildingWing.new(tier, edge, index))
		wing.holes.append(tier)
		return


## Odcinek wspólny ściany wieży `edge` i skrzydła.
func _contact(tower: AABB, wing: AABB, edge: int) -> Vector2:
	var a: Vector2 = CityBlock.edge_range(tower, edge)
	var b: Vector2 = CityBlock.edge_range(wing, edge ^ 1)
	return Vector2(maxf(a.x, b.x), minf(a.y, b.y))


## Drzwi z dachu skrzydła (albo piętra) do wieży, jeśli na tej wysokości mieści się wnętrze.
## Piętro ma też schody w dół na skrzydło pod nim.
func _plan_wing_door(block: CityBlock, index: int) -> void:
	var wing: BuildingWing = block.wings[index]
	var edge: int = wing.tower_edge
	if wing.parent >= 0:
		_plan_wing_stairs(block, index, wing.parent)
	if edge < 0:
		return
	var level: float = wing.top()
	if not is_equal_approx(block.fit_floor_y(level), level):
		return
	var contact: Vector2 = _contact(block.mass, wing.box, edge)
	# Bez piętra stojącego przy tej samej ścianie (drzwi skrzydła obok niego).
	var lo: float = contact.x
	var hi: float = contact.y
	for hole: AABB in wing.holes:
		var span: Vector2 = CityBlock.edge_range(hole, edge ^ 1)
		if span.x - lo > hi - span.y:
			hi = span.x
		else:
			lo = span.y
	if hi - lo < InteriorFloor.DOOR_WIDTH + 2.0:
		return
	var center: float = (lo + hi) * 0.5
	var door_point: Vector3 = CityBlock.edge_point(wing.box, edge ^ 1, center, level)
	var landing: Rect2 = RoofArea.rect_inward(door_point, CityBlock.outward(edge), 3.0, InteriorFloor.DOOR_WIDTH + 1.0)
	if not wing.area().is_free(landing):
		return
	wing.area().reserve(landing)
	block.get_floor(level).add_door(edge, center)


## Schody z dachu skrzydła `upper` w dół na dach `lower` przez wspólną krawędź (dla piętra: krawędź
## dalej od wieży albo boczna). Zajmuje miejsce na obu dachach i robi przerwę w attyce wyższego.
func _plan_wing_stairs(block: CityBlock, upper: int, lower: int) -> void:
	var up: BuildingWing = block.wings[upper]
	var down: BuildingWing = block.wings[lower]
	var rise: float = up.top() - down.top()
	var run: float = RooftopKit.stairs_run(rise)
	for edge: int in 4:
		if edge == (up.tower_edge ^ 1) and up.parent >= 0:
			continue
		var inward: Vector3 = CityBlock.outward(edge)
		var span: Vector2
		if up.parent >= 0:
			# Piętro stoi na skrzydle: schody z każdej krawędzi, za którą jest dach skrzydła.
			span = CityBlock.edge_range(up.box, edge)
		else:
			if _touch_edge(up.box, down.box) != edge:
				continue
			span = _contact(up.box, down.box, edge)
		if span.y - span.x < NOTCH_STAIR_WIDTH + 1.0:
			continue
		var half: float = NOTCH_STAIR_WIDTH * 0.5 + 0.5
		for lateral: float in [(span.x + span.y) * 0.5, span.x + half, span.y - half]:
			var top: Vector3 = CityBlock.edge_point(up.box, edge, lateral, up.top())
			# Od krawędzi z odstępem (bryła piętra jest zajęta z zapasem 0,4 m).
			var foot: Rect2 = RoofArea.rect_inward(top + inward * 0.45, inward, run + 0.15, NOTCH_STAIR_WIDTH + 0.8)
			var landing: Rect2 = RoofArea.rect_inward(top, -inward, 2.5, NOTCH_STAIR_WIDTH + 1.0)
			if not down.area().is_free(foot) or not up.area().is_free(landing):
				continue
			down.area().reserve(foot)
			up.area().reserve(landing)
			up.gaps.append(Vector3(edge, lateral, NOTCH_STAIR_WIDTH + 0.4))
			block.wing_stairs.append({"top": top, "inward": inward, "rise": rise, "upper": upper, "lower": lower})
			return


# --- kształty dachów ----------------------------------------------------------------------------

## Korona L (wycięty narożnik), T (dwa narożniki przy jednej krawędzi) albo U (środek krawędzi):
## wycięcia to tarasy niżej o 3–6 m, ze schodami z korony. Potem ścięte narożniki na całej wysokości.
func _shape_block(block: CityBlock) -> void:
	var rng: RandomNumberGenerator = _shape_rng
	var box: AABB = block.mass
	if box.end.y <= walkway_max_roof and minf(box.size.x, box.size.z) >= 16.0 and rng.randf() < notch_chance \
			and not block.is_hub():
		_plan_notches(block)
	if rng.randf() < chamfer_chance:
		_plan_chamfers(block)
	# Schody i podest na koronie zajęte, zanim przyjdą kładki i moduły (po ustaleniu kształtu).
	for plan: Dictionary in block.notch_stairs:
		var top: Vector3 = plan["top"] as Vector3
		var inward: Vector3 = plan["inward"] as Vector3
		block.area().reserve(RoofArea.rect_inward(top, -inward, 2.5, NOTCH_STAIR_WIDTH + 1.0))
		block.notch_area(plan["notch"] as int).reserve(RoofArea.rect_inward(top, inward,
				RooftopKit.stairs_run(plan["rise"] as float) + 0.6, NOTCH_STAIR_WIDTH + 0.8))


func _plan_chamfers(block: CityBlock) -> void:
	var rng: RandomNumberGenerator = _shape_rng
	var box: AABB = block.mass
	var c: float = minf(rng.randf_range(2.5, 4.5), minf(box.size.x, box.size.z) * 0.18)
	var pattern: int = rng.randi() % 3
	var pick_edge: int = rng.randi() % 4
	for k: int in 4:
		var corner: Vector2 = CityBlock.CORNERS[k]
		var on_annex: bool = false
		for wing_edge: int in block.wing_edges():
			on_annex = on_annex or _corner_on_edge(corner, wing_edge)
		var in_notch: bool = false
		var q: Vector2 = block.corner_point(k)
		for notch: AABB in block.notches:
			in_notch = in_notch or (q.x >= notch.position.x - 0.01 and q.x <= notch.end.x + 0.01
					and q.y >= notch.position.z - 0.01 and q.y <= notch.end.z + 0.01)
		if on_annex or in_notch:
			continue
		# Wszystkie narożniki, dwa przy jednej krawędzi albo co drugi losowo.
		var chosen: bool = pattern == 0 or (pattern == 1 and _corner_on_edge(corner, pick_edge)) \
				or (pattern == 2 and rng.randf() < 0.5)
		if chosen:
			block.chamfers[k] = c


func _corner_on_edge(corner: Vector2, edge: int) -> bool:
	match edge:
		RooftopKit.Edge.MIN_X:
			return corner.x < 0.0
		RooftopKit.Edge.MAX_X:
			return corner.x > 0.0
		RooftopKit.Edge.MIN_Z:
			return corner.y < 0.0
		_:
			return corner.y > 0.0


func _plan_notches(block: CityBlock) -> void:
	var rng: RandomNumberGenerator = _shape_rng
	var box: AABB = block.mass
	var edges: Array[int] = []
	for e: int in 4:
		if not block.wing_edges().has(e):
			edges.append(e)
	var edge: int = edges[rng.randi() % edges.size()]
	var span: Vector2 = CityBlock.edge_range(box, edge)
	var length: float = span.y - span.x
	var depth_max: float = box.size.x if edge <= RooftopKit.Edge.MAX_X else box.size.z
	var rects: Array[AABB] = []
	var kind: int = rng.randi() % 3
	if block.cells.size() > 1 and rng.randf() < 0.5:
		kind = 2
	# Krawędzie prostopadłe do `edge` (na końcach odcinka).
	var low_side: int = RooftopKit.Edge.MIN_Z if edge <= RooftopKit.Edge.MAX_X else RooftopKit.Edge.MIN_X
	var sides: Array[int] = [low_side, low_side + 1]
	match kind:
		0:
			# L: jeden narożnik.
			var at_low: bool = rng.randf() < 0.5
			if block.wing_edges().has(sides[0 if at_low else 1]):
				at_low = not at_low
			if block.wing_edges().has(sides[0 if at_low else 1]):
				return
			var width: float = length * rng.randf_range(0.3, 0.42)
			var from: float = span.x if at_low else span.y - width
			rects.append(_notch_rect(box, edge, from, from + width, depth_max * rng.randf_range(0.3, 0.42)))
		1:
			# T: oba narożniki krawędzi, środek zostaje.
			if block.wing_edges().has(sides[0]) or block.wing_edges().has(sides[1]):
				return
			var depth: float = depth_max * rng.randf_range(0.3, 0.42)
			var width: float = length * rng.randf_range(0.24, 0.32)
			rects.append(_notch_rect(box, edge, span.x, span.x + width, depth))
			rects.append(_notch_rect(box, edge, span.y - width, span.y, depth))
		_:
			# U: środek krawędzi.
			var width: float = length * rng.randf_range(0.3, 0.42)
			var mid: float = (span.x + span.y) * 0.5 + length * rng.randf_range(-0.06, 0.06)
			rects.append(_notch_rect(box, edge, mid - width * 0.5, mid + width * 0.5,
					depth_max * rng.randf_range(0.28, 0.4)))
	# Wysokość uskoku: największa, przy której schody zmieszczą się w każdym tarasie i nad wnętrzami.
	var lowest: float = 0.0
	for storey: InteriorFloor in block.floors:
		lowest = maxf(lowest, storey.y + InteriorFloor.HEIGHT + CityBlock.MIN_ROOF_ABOVE)
	for rise: float in [6.0, 4.5, 3.0]:
		if box.end.y - rise < lowest:
			continue
		var plans: Array[Dictionary] = []
		for rect: AABB in rects:
			var plan: Dictionary = _notch_stair_plan(box, rect, rise)
			if plan.is_empty():
				break
			plans.append(plan)
		if plans.size() < rects.size():
			continue
		block.crown_floor = box.end.y - rise
		for k: int in rects.size():
			var rect: AABB = rects[k]
			rect.size.y = block.crown_floor
			block.notches.append(rect)
			plans[k]["notch"] = k
			block.notch_stairs.append(plans[k])
		return


## Prostokąt wycięcia przy krawędzi `edge`, od `from` do `to` wzdłuż niej, w głąb na `depth`.
func _notch_rect(box: AABB, edge: int, from: float, to: float, depth: float) -> AABB:
	match edge:
		RooftopKit.Edge.MIN_X:
			return AABB(Vector3(box.position.x, 0.0, from), Vector3(depth, box.size.y, to - from))
		RooftopKit.Edge.MAX_X:
			return AABB(Vector3(box.end.x - depth, 0.0, from), Vector3(depth, box.size.y, to - from))
		RooftopKit.Edge.MIN_Z:
			return AABB(Vector3(from, 0.0, box.position.z), Vector3(to - from, box.size.y, depth))
		_:
			return AABB(Vector3(from, 0.0, box.end.z - depth), Vector3(to - from, box.size.y, depth))


## Schody z korony w dół do tarasu: przy tej wewnętrznej ścianie wycięcia, która daje najwięcej miejsca.
## Puste, jeśli się nie mieszczą.
func _notch_stair_plan(box: AABB, notch: AABB, rise: float) -> Dictionary:
	var run: float = RooftopKit.stairs_run(rise) + 1.0
	var best: Dictionary = {}
	var best_room: float = -INF
	for edge: int in 4:
		# Ściana wycięcia leżąca w środku bryły (nie na jej obrysie) = krawędź korony.
		var side_point: Vector3 = CityBlock.edge_point(notch, edge, 0.0, 0.0)
		var outer: Vector3 = CityBlock.edge_point(box, edge, 0.0, 0.0)
		if side_point.distance_to(outer) < 0.01:
			continue
		var along: Vector2 = CityBlock.edge_range(notch, edge)
		var depth: float = notch.size.x if edge <= RooftopKit.Edge.MAX_X else notch.size.z
		if depth < run or along.y - along.x < NOTCH_STAIR_WIDTH + 2.0:
			continue
		var room: float = depth - run
		if room <= best_room:
			continue
		best_room = room
		# Schody przy końcu ściany bliżej obrysu bryły (środek tarasu zostaje wolny).
		var c: float = (along.x + along.y) * 0.5
		var to_outer: float = along.x + NOTCH_STAIR_WIDTH * 0.5 + 1.0
		var box_span: Vector2 = CityBlock.edge_range(box, edge)
		if absf(along.y - box_span.y) < absf(along.x - box_span.x):
			to_outer = along.y - NOTCH_STAIR_WIDTH * 0.5 - 1.0
		if along.y - along.x > NOTCH_STAIR_WIDTH + 6.0:
			c = to_outer
		best = {"top": CityBlock.edge_point(notch, edge, c, box.end.y), "inward": -CityBlock.outward(edge),
				"rise": rise}
	return best


# --- kładki ---------------------------------------------------------------------------------------

## Kładki między sąsiednimi blokami: dach–dach (schody na niższym), dach–drzwi wyższej bryły,
## a do bazy tylko jedna: z dachu przed bramą.
func _build_walkways() -> void:
	var done: Dictionary = {}
	for pair: Array in _neighbour_pairs():
		var a: int = pair[0] as int
		var b: int = pair[1] as int
		var cell: Vector2i = pair[2] as Vector2i
		var other: Vector2i = pair[3] as Vector2i
		var key: int = mini(a, b) * 1000 + maxi(a, b)
		if a == _base_block or b == _base_block or done.has(key):
			continue
		done[key] = true
		var ring: int = maxi(_ring(cell), _ring(other))
		var chance: float = walkway_chance_mid if ring <= mid_rings else walkway_chance_outer
		if a == _gate_block or b == _gate_block:
			chance = maxf(chance, 0.75)
		if _blocks[a].is_hub() or _blocks[b].is_hub():
			chance = maxf(chance, hub_walkway_chance)
		if _rng.randf() < chance:
			_try_walkway(a, b, other.x != cell.x)
	_build_gate_walkway()


## Pary sąsiednich komórek: [blok a, blok b, komórka a, komórka b] (b na +X albo +Z od a).
func _neighbour_pairs() -> Array[Array]:
	var pairs: Array[Array] = []
	for i: int in grid_size:
		for j: int in grid_size:
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var cell := Vector2i(i, j)
				var other: Vector2i = cell + step
				if other.x >= grid_size or other.y >= grid_size:
					continue
				var a: int = _cell_block[_cell_index(cell)]
				var b: int = _cell_block[_cell_index(other)]
				if a != b:
					pairs.append([a, b, cell, other])
	return pairs


func _build_gate_walkway() -> void:
	var base: CityBlock = _blocks[_base_block]
	var gate: CityBlock = _blocks[_gate_block]
	var span: Vector2 = CityBlock.edge_range(base.mass, _gate_edge)
	var c: float = (span.x + span.y) * 0.5
	var roof_end: Dictionary = _roof_end(_gate_block, _gate_edge ^ 1, c)
	var gate_end: Dictionary = _door_end(_base_block, _gate_edge, start_height)
	if roof_end.is_empty() or not _link(roof_end, gate_end, c, RooftopKit.Style.PIPES):
		push_error("Brak kładki do bramy bazy")
	gate.area()


func _try_walkway(a_index: int, b_index: int, along_x: bool) -> void:
	var a: CityBlock = _blocks[a_index]
	var b: CityBlock = _blocks[b_index]
	var edge_a: int = RooftopKit.Edge.MAX_X if along_x else RooftopKit.Edge.MAX_Z
	var edge_b: int = edge_a ^ 1
	# Pary ścian naprzeciw siebie (wieża albo skrzydło), najpierw o najmniejszej różnicy wysokości.
	var pairs: Array[Array] = []
	for face_a: Dictionary in a.faces(edge_a):
		for face_b: Dictionary in b.faces(edge_b):
			pairs.append([face_a, face_b])
	pairs.sort_custom(func(p: Array, q: Array) -> bool:
		return _face_rise(p) < _face_rise(q))
	# Do węzła (wieża ze skrzydłami) mogą prowadzić dwie kładki na różnych poziomach.
	var limit: int = 2 if a.is_hub() or b.is_hub() else 1
	var used: Array[Dictionary] = []
	for pair: Array in pairs:
		if used.has(pair[0]) or used.has(pair[1]):
			continue
		if _try_faces(a_index, b_index, edge_a, pair[0] as Dictionary, pair[1] as Dictionary, _roof_style()):
			used.append_array(pair)
			if used.size() >= limit * 2:
				return


func _face_rise(pair: Array) -> float:
	return absf(((pair[0] as Dictionary)["box"] as AABB).end.y - ((pair[1] as Dictionary)["box"] as AABB).end.y)


## Kładka między ścianą `face_a` bloku a i `face_b` bloku b: dach–dach (schody do 6 m) albo z niższego dachu
## do drzwi w wyższej wieży.
func _try_faces(a_index: int, b_index: int, edge_a: int, face_a: Dictionary, face_b: Dictionary,
		style: RooftopKit.Style) -> bool:
	var edge_b: int = edge_a ^ 1
	var roof_a: AABB = face_a["box"] as AABB
	var roof_b: AABB = face_b["box"] as AABB
	# Kładka w środkowej części wspólnego odcinka ścian (narożniki zostają dla rekwizytów).
	var range_a: Vector2 = face_a["span"] as Vector2
	var range_b: Vector2 = face_b["span"] as Vector2
	var lo: float = maxf(range_a.x, range_b.x)
	var hi: float = minf(range_a.y, range_b.y)
	if hi - lo < RooftopKit.WALKWAY_WIDTH * 3.0 or minf(roof_a.end.y, roof_b.end.y) > walkway_max_roof:
		return false
	var rise: float = absf(roof_b.end.y - roof_a.end.y)
	if rise <= stair_max_rise and maxf(roof_a.end.y, roof_b.end.y) <= walkway_max_roof:
		for c: float in _laterals(lo, hi, rise > 0.05):
			if _link(_face_end(a_index, edge_a, face_a), _face_end(b_index, edge_b, face_b), c, style):
				return true
		return false
	# Sąsiad dużo wyższy: kładka z niższego dachu do drzwi w jego wieży (na poziomie dachu albo wyżej, ze schodami).
	var low_is_a: bool = roof_a.end.y < roof_b.end.y
	var high_index: int = b_index if low_is_a else a_index
	var high: CityBlock = _blocks[high_index]
	var high_edge: int = edge_b if low_is_a else edge_a
	var high_face: Dictionary = face_b if low_is_a else face_a
	var low_face: Dictionary = face_a if low_is_a else face_b
	var low_roof: AABB = roof_a if low_is_a else roof_b
	if (high_face["roof"] as int) != CityBlock.MASS or not _can_host(high_index):
		return false
	var level: float = high.fit_floor_y(low_roof.end.y)
	if is_nan(level):
		return false
	for c: float in _laterals(lo, hi, level - low_roof.end.y > 0.05):
		if _door_blocked(high, level, high_edge, c):
			continue
		var low_end: Dictionary = _face_end(a_index if low_is_a else b_index, edge_a if low_is_a else edge_b, low_face)
		var door_end: Dictionary = _door_end(high_index, high_edge, level)
		var linked: bool = _link(low_end, door_end, c, style) if low_is_a else _link(door_end, low_end, c, style)
		if linked:
			high.get_floor(level).add_door(high_edge, c)
			return true
	return false


## Pozycje kładki wzdłuż krawędzi do wypróbowania: ze schodami obok środka dachu (tam stają cele zleceń).
func _laterals(lo: float, hi: float, stairs: bool) -> Array[float]:
	var mid: float = (lo + hi) * 0.5
	var offset: float = RoofArea.CENTER_SIZE * 0.5 + RooftopKit.WALKWAY_WIDTH * 0.5 + 0.5
	var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
	var result: Array[float] = [mid if stairs else mid + _rng.randf_range(-0.2, 0.2) * (hi - lo)]
	for s: float in ([side, -side] if stairs else []):
		for extra: float in [0.0, 3.0]:
			var c: float = mid + s * (offset + extra)
			if c - RooftopKit.WALKWAY_WIDTH > lo and c + RooftopKit.WALKWAY_WIDTH < hi:
				result.append(c)
	# Na zatłoczonych dachach (skrzydła węzłów) dalsze pozycje wzdłuż całej wspólnej ściany.
	var c2: float = lo + RooftopKit.WALKWAY_WIDTH + 0.5
	while c2 < hi - RooftopKit.WALKWAY_WIDTH - 0.5:
		if not result.has(c2):
			result.append(c2)
		c2 += 2.0
	return result


func _roof_style() -> RooftopKit.Style:
	var roll: float = _rng.randf()
	if roll < 0.5:
		return RooftopKit.Style.TRUSS
	if roll < 0.7:
		return RooftopKit.Style.PIPES
	if roll < 0.88:
		return RooftopKit.Style.SUSPENSION
	return RooftopKit.Style.BOOM


## Koniec kładki na dachu widocznym od strony `edge` w pozycji `c` (wieża albo skrzydło); pusty = brak.
func _roof_end(block_index: int, edge: int, c: float) -> Dictionary:
	var face: Dictionary = _blocks[block_index].face_at(edge, c)
	return {} if face.is_empty() else _face_end(block_index, edge, face)


func _face_end(block_index: int, edge: int, face: Dictionary) -> Dictionary:
	var roof: AABB = face["box"] as AABB
	return {"block": block_index, "box": roof, "edge": edge, "level": roof.end.y, "roof": true,
			"roof_id": face["roof"]}


## Koniec kładki w drzwiach bryły na wysokości `level`.
func _door_end(block_index: int, edge: int, level: float) -> Dictionary:
	return {"block": block_index, "box": _blocks[block_index].mass, "edge": edge, "level": level, "roof": false,
			"roof_id": CityBlock.MASS}


## Kładka między końcami `a` i `b` w pozycji `c` wzdłuż krawędzi: pomost poziomy na wyższym z poziomów,
## niższy koniec musi być dachem (schody w dół na dach). Sprawdza miejsce na dachach, potem buduje.
func _link(a: Dictionary, b: Dictionary, c: float, style: RooftopKit.Style) -> bool:
	var deck: float = maxf(a["level"] as float, b["level"] as float)
	var plans: Array[Rect2] = []
	for end: Dictionary in [a, b]:
		var rise: float = deck - (end["level"] as float)
		if not (end["roof"] as bool):
			plans.append(Rect2())
			if rise > 0.05:
				return false
			continue
		if rise > stair_max_rise:
			return false
		var depth: float = RooftopKit.stairs_run(rise) + 0.4 if rise > 0.05 else 2.5
		var box: AABB = end["box"] as AABB
		var edge: int = end["edge"] as int
		var rect: Rect2 = RoofArea.rect_inward(CityBlock.edge_point(box, edge, c, box.end.y),
				-CityBlock.outward(edge), depth, RooftopKit.WALKWAY_WIDTH + 0.6)
		var area: RoofArea = _blocks[end["block"] as int].roof_area(end["roof_id"] as int)
		if not area.is_free(rect):
			return false
		plans.append(rect)
	var points: Array[Vector3] = []
	var runs: Array[float] = []
	for k: int in 2:
		var end: Dictionary = [a, b][k] as Dictionary
		var box: AABB = end["box"] as AABB
		var edge: int = end["edge"] as int
		var top: Vector3 = CityBlock.edge_point(box, edge, c, deck)
		points.append(top)
	# Nad wąskim zaułkiem most wiszący to same pylony: zwykła kratownica.
	if style == RooftopKit.Style.SUSPENSION and points[0].distance_to(points[1]) < SHORT_WALKWAY:
		style = RooftopKit.Style.TRUSS
	for k: int in 2:
		var end: Dictionary = [a, b][k] as Dictionary
		var edge: int = end["edge"] as int
		var top: Vector3 = points[k]
		var rise: float = deck - (end["level"] as float)
		runs.append(RooftopKit.stairs_run(rise) if rise > 0.05 else 0.0)
		if not (end["roof"] as bool):
			continue
		var block: CityBlock = _blocks[end["block"] as int]
		block.roof_area(end["roof_id"] as int).reserve(plans[k])
		block.add_gap(end["roof_id"] as int, Vector3(edge, c, RooftopKit.WALKWAY_WIDTH + 0.6))
		if rise > 0.05:
			_kit.stairs(top, -CityBlock.outward(edge), rise, RooftopKit.WALKWAY_WIDTH)
	_kit.walkway(points[0], points[1], RooftopKit.WALKWAY_WIDTH, style)
	for k: int in 2:
		var end: Dictionary = [a, b][k] as Dictionary
		if (end["roof"] as bool) and runs[k] == 0.0:
			_kit.landing_marks(points[k], -CityBlock.outward(end["edge"] as int), RooftopKit.WALKWAY_WIDTH)
	var both_roofs: bool = (a["roof"] as bool) and (b["roof"] as bool)
	walkways.append({"from": a["block"], "to": b["block"], "start": points[0], "end": points[1],
			"kind": "roof" if both_roofs else "door", "style": style,
			"from_box": a["box"], "to_box": b["box"], "from_y": a["level"], "to_y": b["level"],
			"from_run": runs[0], "to_run": runs[1]})
	# Pod kładką dachową zwisa kabel (wygląd z konceptu A3).
	if both_roofs and style == RooftopKit.Style.TRUSS and _kit.rng.randf() < 0.6:
		var drop := Vector3.DOWN * _kit.rng.randf_range(2.0, 5.0)
		var along: Vector3 = (points[1] - points[0]).normalized()
		var shift: Vector3 = Vector3(along.z, 0.0, along.x).abs() * _kit.rng.randf_range(-6.0, 6.0)
		_kit.sagging_cable(points[0] + drop + shift, points[1] + drop + shift, _kit.rng.randf_range(1.5, 4.0))
	return true


## Bryła bazy ma własne wnętrze (`BaseKit`).
func _can_host(block_index: int) -> bool:
	return block_index != _base_block


## Czy na tej wysokości i ścianie są już drzwi blisko `center`.
func _door_blocked(block: CityBlock, level: float, edge: int, center: float) -> bool:
	var span: Vector2 = block.wall_range(edge)
	if center < span.x + InteriorFloor.DOOR_WIDTH or center > span.y - InteriorFloor.DOOR_WIDTH \
			or block.wing_blocks_door(edge, center, level):
		return true
	for storey: InteriorFloor in block.floors:
		if absf(storey.y - level) > 0.01:
			continue
		for door: Vector3 in storey.doors:
			if int(door.x) == edge and absf(door.y - center) < InteriorFloor.DOOR_WIDTH + 3.0:
				return true
	return false


## Kładki drzwi–drzwi w połowie wysokości (zadaszone korytarze) i belki nad ulicami.
func _build_connections() -> void:
	var done: Dictionary = {}
	for pair: Array in _neighbour_pairs():
		var a: int = pair[0] as int
		var b: int = pair[1] as int
		var key: int = mini(a, b) * 1000 + maxi(a, b)
		if done.has(key) or a == _base_block or b == _base_block:
			continue
		done[key] = true
		_maybe_connect(a, b, (pair[3] as Vector2i).x != (pair[2] as Vector2i).x)


## Czy w pozycji `c` krawędzi obrysu `edge` stoi ściana wieży (a nie skrzydło).
func _faces_mass(block: CityBlock, edge: int, c: float) -> bool:
	var face: Dictionary = block.face_at(edge, c)
	return not face.is_empty() and (face["roof"] as int) == CityBlock.MASS


func _maybe_connect(a_index: int, b_index: int, along_x: bool) -> void:
	var a: CityBlock = _blocks[a_index]
	var b: CityBlock = _blocks[b_index]
	var edge_a: int = RooftopKit.Edge.MAX_X if along_x else RooftopKit.Edge.MAX_Z
	var edge_b: int = edge_a ^ 1
	var range_a: Vector2 = CityBlock.edge_range(a.bounds(), edge_a)
	var range_b: Vector2 = CityBlock.edge_range(b.bounds(), edge_b)
	var lo: float = maxf(range_a.x, range_b.x)
	var hi: float = minf(range_a.y, range_b.y)
	var top: float = minf(a.mass.end.y, b.mass.end.y)
	if hi - lo < 10.0:
		return
	var c: float = (lo + hi) * 0.5 + _rng.randf_range(-0.2, 0.2) * (hi - lo)

	if top > 22.0 and _rng.randf() < bridge_chance and _faces_mass(a, edge_a, c) and _faces_mass(b, edge_b, c):
		var level: float = a.fit_floor_y(_rng.randf_range(CityBlock.MIN_FLOOR_Y + 2.0, top - 10.0))
		if not is_nan(level) and is_equal_approx(b.fit_floor_y(level), level) \
				and not _door_blocked(a, level, edge_a, c) and not _door_blocked(b, level, edge_b, c):
			var style: RooftopKit.Style = RooftopKit.Style.CORRIDOR if _rng.randf() < 0.6 else RooftopKit.Style.PIPES
			if _link(_door_end(a_index, edge_a, level), _door_end(b_index, edge_b, level), c, style):
				a.get_floor(level).add_door(edge_a, c)
				b.get_floor(level).add_door(edge_b, c)

	if top > 20.0 and _rng.randf() < beam_chance:
		var axis: int = Vector3.AXIS_X if along_x else Vector3.AXIS_Z
		var start: float = a.bounds().end[axis]
		var finish: float = b.bounds().position[axis]
		var beam := Vector3(0.6, 0.6, 0.6)
		beam[axis] = finish - start + 1.0
		var pos := Vector3.ZERO
		pos[axis] = (start + finish) * 0.5
		pos.y = _rng.randf_range(15.0, top - 2.0)
		var wall_a: Vector2 = a.wall_range(edge_a)
		var wall_b: Vector2 = b.wall_range(edge_b)
		var lateral: float = clampf(c + _rng.randf_range(-6.0, 6.0), maxf(lo, maxf(wall_a.x, wall_b.x)) + 1.0,
				minf(hi, minf(wall_a.y, wall_b.y)) - 1.0)
		if along_x:
			pos.z = lateral
		else:
			pos.x = lateral
		_add_box(pos, beam, _style.concrete)


# --- wnętrza --------------------------------------------------------------------------------------

## Dodatkowe pomieszczenia z balkonami, tunele na wylot (wyjście na kładkę, dach sąsiada albo balkon)
## i rodzaj każdego wnętrza.
func _finish_floors() -> void:
	var added: int = 0
	var attempts: int = 0
	while added < extra_rooms and attempts < 200:
		attempts += 1
		var index: int = _rng.randi() % _blocks.size()
		var block: CityBlock = _blocks[index]
		if not _can_host(index) or block.mass.size.y < 40.0:
			continue
		var level: float = block.fit_floor_y(_rng.randf_range(CityBlock.MIN_FLOOR_Y + 6.0, block.mass.end.y - 12.0))
		var edge: int = _rng.randi() % 4
		if is_nan(level):
			continue
		var span: Vector2 = CityBlock.edge_range(block.mass, edge)
		var center: float = (span.x + span.y) * 0.5
		if _door_blocked(block, level, edge, center):
			continue
		block.get_floor(level).add_door(edge, center, true)
		added += 1

	for index: int in _blocks.size():
		for storey: InteriorFloor in _blocks[index].floors.duplicate():
			if storey.doors.size() == 1 and _rng.randf() < tunnel_chance:
				_extend_tunnel(index, storey)

	for block: CityBlock in _blocks:
		for storey: InteriorFloor in block.floors:
			var straight: bool = storey.doors.size() >= 2 and storey.is_straight()
			storey.kind = InteriorFloor.Kind.TUNNEL if straight else InteriorFloor.Kind.ROOM
			if straight or _rng.randf() >= room_balcony_chance:
				continue
			# Drugie wejście do pomieszczenia: balkon na wolnej ścianie.
			var edge: int = _rng.randi() % 4
			var span: Vector2 = CityBlock.edge_range(block.mass, edge)
			var center: float = (span.x + span.y) * 0.5
			if not storey.has_door_on(edge) \
					and not _door_blocked(block, storey.y, edge, center):
				storey.add_door(edge, center, true)


## Drzwi naprzeciwko jedynych drzwi wnętrza; za nimi kładka na dach sąsiada (ze schodami w dół),
## kładka do drzwi sąsiada na tej samej wysokości albo balkon.
func _extend_tunnel(index: int, storey: InteriorFloor) -> void:
	var block: CityBlock = _blocks[index]
	var exit_edge: int = int(storey.doors[0].x) ^ 1
	var c: float = storey.doors[0].y
	var exit_span: Vector2 = block.wall_range(exit_edge)
	if block.wing_blocks_door(exit_edge, c, storey.y) or c < exit_span.x + InteriorFloor.DOOR_WIDTH \
			or c > exit_span.y - InteriorFloor.DOOR_WIDTH:
		return
	var point: Vector3 = CityBlock.edge_point(block.mass, exit_edge, c, storey.y)
	var out: Vector3 = CityBlock.outward(exit_edge)
	var other_index: int = _block_at(point + out * (street_width + 2.0))
	var facing: int = exit_edge ^ 1
	var other_face: Dictionary = {}
	if other_index >= 0 and other_index != index and other_index != _base_block and _faces_mass(block, exit_edge, c):
		other_face = _blocks[other_index].face_at(facing, c)
	if not other_face.is_empty():
		var other: CityBlock = _blocks[other_index]
		var roof: AABB = other_face["box"] as AABB
		var span: Vector2 = other_face["span"] as Vector2
		var roof_point: Vector3 = CityBlock.edge_point(roof, facing, c, roof.end.y)
		if c > span.x + 2.5 and c < span.y - 2.5 and (roof_point - point).dot(out) > 2.0:
			var door_end: Dictionary = _door_end(index, exit_edge, storey.y)
			var style: RooftopKit.Style = RooftopKit.Style.TRUSS if _rng.randf() < 0.6 else RooftopKit.Style.CORRIDOR
			if roof.end.y <= walkway_max_roof and _link(door_end, _roof_end(other_index, facing, c), c, style):
				storey.add_door(exit_edge, c)
				return
			if (other_face["roof"] as int) == CityBlock.MASS and is_equal_approx(other.fit_floor_y(storey.y), storey.y) \
					and not _door_blocked(other, storey.y, facing, c) \
					and _link(door_end, _door_end(other_index, facing, storey.y), c, style):
				storey.add_door(exit_edge, c)
				other.get_floor(storey.y).add_door(facing, c)
				return
	storey.add_door(exit_edge, c, true)


func _block_at(pos: Vector3) -> int:
	var step: float = block_size + street_width
	var offset: float = (grid_size - 1) * 0.5
	var cell := Vector2i(roundi(pos.x / step + offset), roundi(pos.z / step + offset))
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_size or cell.y >= grid_size:
		return -1
	return _cell_block[_cell_index(cell)]


# --- budowa ---------------------------------------------------------------------------------------

func _build_blocks() -> void:
	_style_blocks()
	for index: int in _blocks.size():
		var block: CityBlock = _blocks[index]
		if index == _base_block:
			_base_kit = BaseKit.new(_kit, _style)
			_base_kit.build(block.mass, start_height, _gate_edge, self)
			continue
		_interiors.build_mass(block)
		# Węzeł: szklana wieża na biurowym cokole skrzydeł.
		var wing_mat: Material = block.material
		if block.is_hub():
			wing_mat = _style.pick(CityStyle.Facade.OFFICE, _style_rng)
		for wing: BuildingWing in block.wings:
			_add_box(wing.box.get_center(), wing.box.size, wing_mat)
		_decorate_building(block)
		if _style.is_corporate(block.material):
			_facades.corporate_neon(block, _base_center())


## Poziom ulicy (budy, stragany, ogień, światła), rury na fasadach oraz kable, rury i girlandy żarówek
## nad ulicami między sąsiednimi blokami (bez losowań: wybór z hasha pozycji).
func _dress_streets() -> void:
	var lights: Node3D = null
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		lights = Node3D.new()
		lights.name = "StreetLights"
		add_child(lights)
	var street := StreetKit.new(_builder, _style, lights)
	street.ground = RoadKit.CURB
	street.soft_blockers = _streets.carriageways()
	street.soft_blockers.append_array(_roads.props)
	var bounds: Array[AABB] = []
	for block: CityBlock in _blocks:
		bounds.append(block.bounds())
	for index: int in _blocks.size():
		var block: CityBlock = _blocks[index]
		var others: Array[AABB] = bounds.duplicate()
		others.remove_at(index)
		street.dress_block(block, others, not _style.is_corporate(block.material))
		if index != _base_block and not _style.is_corporate(block.material):
			_facades.facade_pipes(block)
	_street_spots = street.empty_spots
	_viaducts.dress_bazaar(street)
	var done: Dictionary = {}
	for i: int in grid_size:
		for j: int in grid_size:
			var a: int = _cell_block[_cell_index(Vector2i(i, j))]
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var other := Vector2i(i, j) + step
				if a < 0 or other.x >= grid_size or other.y >= grid_size:
					continue
				var b: int = _cell_block[_cell_index(other)]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if b < 0 or a == b or a == _base_block or b == _base_block or done.has(key):
					continue
				done[key] = true
				var edge: int = RooftopKit.Edge.MAX_X if step.x == 1 else RooftopKit.Edge.MAX_Z
				_facades.street_crossing(_blocks[a], _blocks[b], edge, walkways)


## Fasady bloków wg wysokości i roli (osobne ziarno: układ miasta zostaje).
func _style_blocks() -> void:
	_style_rng.seed = random_seed + 1111
	for index: int in _blocks.size():
		var block: CityBlock = _blocks[index]
		block.material = _style.base_facade if index == _base_block else _style.facade_for(block, _style_rng)


## Attyki, moduły dachów, rekwizyty, wystające belki i dźwigi.
func _build_roofs() -> void:
	var cranes_left: int = crane_count
	for index: int in _blocks.size():
		var block: CityBlock = _blocks[index]
		if block.is_shaped():
			_build_shaped_roof(block)
		else:
			_kit.parapet(block.mass, block.mass_gaps)
		for k: int in block.wings.size():
			_build_wing_roof(block, k)
		if index == _base_block:
			continue
		var area: RoofArea = block.area()
		var roof: AABB = block.mass
		var free: Array[Vector2] = []
		if _outpost_blocks.has(index):
			_build_outpost(index)
		else:
			var forbidden: Array[int] = block.wing_edges()
			var size: float = roof.size.x * roof.size.z
			var count: int = modules_per_roof.x if size < 450.0 else (modules_per_roof.y if size < 900.0 else modules_per_roof.z)
			if _ring(block.cells[0]) > mid_rings + 1 and _kit.rng.randf() < 0.5:
				count -= 1
			_modules.decorate(area, count, forbidden)
			free = _kit.roof_props(area, prop_chance)
		var none: Array[int] = []
		for k: int in block.notches.size():
			if _kit.rng.randf() < 0.5:
				_modules.decorate(block.notch_area(k), 1, none)
			_kit.roof_props(block.notch_area(k), prop_chance * 0.6)
		for wing: BuildingWing in block.wings:
			if _kit.rng.randf() < (0.35 if wing.parent >= 0 else 0.6):
				_modules.decorate(wing.area(), 1, none)
			_kit.roof_props(wing.area(), prop_chance * 0.8)
		# Dźwig na wolnym narożniku średnio wysokiego budynku w zewnętrznym pierścieniu.
		if cranes_left > 0 and _ring(block.cells[0]) == mid_rings + 1 and not free.is_empty() \
				and roof.end.y > 35.0 and roof.end.y < 80.0 and _kit.rng.randf() < 0.35:
			var corner: Vector2 = free[0]
			var center: Vector3 = roof.get_center()
			var base := Vector3(center.x + corner.x * (roof.size.x * 0.5 - 2.0), roof.end.y,
					center.z + corner.y * (roof.size.z * 0.5 - 2.0))
			_kit.crane(base, _base_center() - base)
			cranes_left -= 1
		# Dwuteownik wystający nad ulicę z krawędzi bez kładki i przybudówki.
		if _kit.rng.randf() < cantilever_chance:
			var edge: int = _kit.rng.randi() % 4
			var used: bool = block.wing_edges().has(edge)
			for gap: Vector3 in block.mass_gaps:
				used = used or int(gap.x) == edge
			var span: Vector2 = CityBlock.edge_range(roof, edge)
			var lateral: float = (span.x + span.y) * 0.5 + _kit.rng.randf_range(-3.0, 3.0)
			if not used and not block.edge_notched(edge, lateral, 2.0) and _faces_mass(block, edge, lateral):
				var out: Vector3 = CityBlock.outward(edge)
				var base: Vector3 = CityBlock.edge_point(roof, edge, lateral, roof.end.y - 0.4)
				_kit.cantilever(base, out, _kit.rng.randf_range(4.0, 7.0))


## Dach skrzydła: attyka bez odcinków przy wyższych bryłach (tam jest ściana), z przerwami na kładki
## i schody; schody z niego w dół na niższe skrzydło.
func _build_wing_roof(block: CityBlock, index: int) -> void:
	var wing: BuildingWing = block.wings[index]
	var box: AABB = wing.box
	var openings: Array[Rect2] = []
	for gap: Vector3 in wing.gaps:
		openings.append(RooftopKit.gap_rect(box, gap))
	var others: Array[AABB] = [block.mass]
	for other: BuildingWing in block.wings:
		if other != wing:
			others.append(other.box)
	for edge: int in 4:
		var line: Vector3 = CityBlock.edge_point(box, edge, 0.0, 0.0)
		for other: AABB in others:
			if other.end.y <= box.end.y + 0.3 or other.position.y > box.end.y - 0.3:
				continue
			if CityBlock.edge_point(other, edge ^ 1, 0.0, 0.0).distance_to(line) > 0.01:
				continue
			var a: Vector2 = CityBlock.edge_range(box, edge)
			var b: Vector2 = CityBlock.edge_range(other, edge ^ 1)
			var lo: float = maxf(a.x, b.x)
			var hi: float = minf(a.y, b.y)
			if hi > lo:
				openings.append(RooftopKit.gap_rect(box, Vector3(edge, (lo + hi) * 0.5, hi - lo + 0.6)))
	var segments: Array[Array] = []
	for edge: int in 4:
		var span: Vector2 = CityBlock.edge_range(box, edge)
		var a: Vector3 = CityBlock.edge_point(box, edge, span.x, 0.0)
		var b: Vector3 = CityBlock.edge_point(box, edge, span.y, 0.0)
		var inward: Vector3 = -CityBlock.outward(edge)
		segments.append([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(inward.x, inward.z)])
	_kit.parapet_outline(segments, box.end.y, openings)
	for plan: Dictionary in block.wing_stairs:
		if (plan["upper"] as int) == index:
			_kit.stairs(plan["top"] as Vector3, plan["inward"] as Vector3, plan["rise"] as float, NOTCH_STAIR_WIDTH)


## Dach bloku o kształcie L/T/U albo ze ściętymi narożnikami: attyka po obrysie korony (z przerwami
## na kładki i schody), schody z korony na tarasy w wycięciach i attyki tarasów od strony ulicy.
func _build_shaped_roof(block: CityBlock) -> void:
	var box: AABB = block.mass
	var openings: Array[Rect2] = []
	for gap: Vector3 in block.mass_gaps:
		openings.append(RooftopKit.gap_rect(box, gap))
	for plan: Dictionary in block.notch_stairs:
		var top: Vector3 = plan["top"] as Vector3
		var inward: Vector3 = plan["inward"] as Vector3
		openings.append(RoofArea.rect_inward(top - inward, inward, 2.0, NOTCH_STAIR_WIDTH + 0.2))
		_kit.stairs(top, inward, plan["rise"] as float, NOTCH_STAIR_WIDTH)
	_kit.parapet_outline(block.crown_outline(), box.end.y, openings)
	var none: Array[Rect2] = []
	for notch: AABB in block.notches:
		var segments: Array[Array] = []
		for edge: int in 4:
			var side: Vector3 = CityBlock.edge_point(notch, edge, 0.0, 0.0)
			if side.distance_to(CityBlock.edge_point(box, edge, 0.0, 0.0)) > 0.01:
				continue
			var span: Vector2 = CityBlock.edge_range(notch, edge)
			var a: Vector3 = CityBlock.edge_point(notch, edge, span.x, 0.0)
			var b: Vector3 = CityBlock.edge_point(notch, edge, span.y, 0.0)
			var inward: Vector3 = -CityBlock.outward(edge)
			segments.append([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(inward.x, inward.z)])
		_kit.parapet_outline(segments, block.crown_floor, none)


func _decorate_building(block: CityBlock) -> void:
	var box: AABB = block.mass
	var mat: Material = block.material
	var center: Vector3 = box.get_center()
	var top: float = box.end.y
	# Wąska „korona” na wysokich budynkach.
	if top > 70.0 and not block.has_notches():
		var crown := Vector3(box.size.x * 0.55, _rng.randf_range(8.0, 20.0), box.size.z * 0.55)
		_add_box(Vector3(center.x, top + crown.y * 0.5, center.z), crown, mat)
	# Świecący pas na fasadzie (cyjan = korporacja, pomarańcz = opór): listwy na licach, nie płyta przez wnętrza.
	if _rng.randf() < 0.35:
		var band_mat: StandardMaterial3D = _cyan if _rng.randf() < 0.7 else _orange
		var band_y: float = _band_height(block, minf(_rng.randf_range(0.3, 0.9) * top, block.solid_top() - 1.0))
		var outline: PackedVector2Array = block.footprint(0.06)
		for k: int in outline.size():
			var a: Vector2 = outline[k]
			var b: Vector2 = outline[(k + 1) % outline.size()]
			var reach: Vector2 = (b - a).normalized() * 0.06
			_builder.add_beam(Vector3(a.x - reach.x, band_y, a.y - reach.y), Vector3(b.x + reach.x, band_y, b.y + reach.y),
					Vector2(0.12, 0.5), band_mat, false, false)


## Wysokość pasa na fasadzie poza piętrami z oknami (najbliższa `wanted`).
func _band_height(block: CityBlock, wanted: float) -> float:
	var y: float = wanted
	for storey: InteriorFloor in block.floors:
		if y > storey.y - 0.5 and y < storey.y + InteriorFloor.HEIGHT + 0.5:
			var below: float = storey.y - 0.6
			var above: float = storey.y + InteriorFloor.HEIGHT + 0.6
			var up_ok: bool = above < block.solid_top() - 0.5
			y = above if up_ok and (below < 2.0 or absf(above - wanted) < absf(below - wanted)) else below
	return y


## Baza w hali: strefa bazy (łup, warsztat, bezpieczeństwo), handlarz, start gracza.
func _create_base() -> void:
	var spawn := Transform3D(Basis.IDENTITY, _base_kit.spawn_point)
	player.global_transform = spawn
	player.set_spawn(spawn)
	var base := ExtractionPoint.new()
	base.show_pad = false
	base.area_size = _base_kit.hall_size
	# Napis na plandece nad bramą (z zewnątrz; z hali przez bramę i okna go nie widać).
	base.label_offset = _base_kit.gate_point - _base_kit.hall_center + CityBlock.outward(_gate_edge) \
			* BaseKit.GATE_BANNER_OUT + Vector3.UP * BaseKit.GATE_BANNER_Y
	base.label_facing = CityBlock.outward(_gate_edge)
	base.position = _base_kit.hall_center
	add_child(base)
	var merchant := Merchant.new()
	merchant.name = "Merchant"
	merchant.position = _base_kit.merchant_position
	merchant.rotation.y = _base_kit.merchant_yaw
	add_child(merchant)
	var dropper := LootDropper.new()
	dropper.name = "LootDropper"
	add_child(dropper)
	# Zlecenia: cele tylko na dachach niższych niż `contract_max_roof` (bez wież).
	var contracts := ContractManager.new()
	contracts.name = "Contracts"
	add_child(contracts)
	var contract_roofs: Array[AABB] = []
	for area: RoofArea in _enemy_areas(contract_max_roof):
		contract_roofs.append(area.walk)
	contracts.setup(contract_roofs, base.position)


## Strażnicy na najbliższych niższych dachach, na wolnym miejscu przy krawędzi od strony bazy.
func _spawn_guards() -> void:
	var start: Vector3 = _base_center()
	var candidates: Array[RoofArea] = _enemy_areas(guard_max_roof)
	candidates.sort_custom(func(a: RoofArea, b: RoofArea) -> bool:
		return a.walk.get_center().distance_squared_to(start) < b.walk.get_center().distance_squared_to(start))
	var placed: int = 0
	var spots: Array[Vector3] = []
	for area: RoofArea in candidates:
		if placed >= guard_count:
			break
		var crowded: bool = false
		for other: Vector3 in spots:
			crowded = crowded or other.distance_to(area.walk.get_center()) < guard_spacing
		if crowded:
			continue
		var spot: Vector3 = _guard_spot(area, start)
		if not spot.is_finite() or in_safe_zone(spot):
			continue
		spots.append(area.walk.get_center())
		var roof: AABB = area.walk
		var guard := GUARD_SCENE.instantiate() as GuardEnemy
		guard.position = spot + Vector3.UP * 0.05
		var look: Vector3 = start - guard.position
		guard.rotation.y = atan2(-look.x, -look.z)
		var margin := Vector3(1.5, 0.0, 1.5)
		guard.patrol_bounds = AABB(Vector3(roof.position.x, roof.end.y, roof.position.z) + margin,
				Vector3(roof.size.x, 4.0, roof.size.z) - margin * 2.0)
		add_child(guard)
		placed += 1


## Wieżyczki w narożnikach dachów (od strony dachu patrzą na zewnątrz), z dala od bazy i od siebie.
func _spawn_turrets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 707
	var base: Vector3 = _base_center()
	var areas: Array[RoofArea] = []
	for area: RoofArea in _enemy_areas(walkway_max_roof + 25.0):
		var c: Vector3 = area.walk.get_center()
		var dist: float = Vector2(c.x - base.x, c.z - base.z).length()
		if dist > enemy_safe_radius + heavy_enemy_margin and dist < 170.0 and area.walk.size.x > 6.0 \
				and area.walk.size.z > 6.0:
			areas.append(area)
	for k: int in range(areas.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: RoofArea = areas[k]
		areas[k] = areas[swap]
		areas[swap] = tmp
	var placed: Array[Vector3] = []
	for area: RoofArea in areas:
		if placed.size() >= turret_count:
			break
		var roof: AABB = area.walk
		var center := Vector2(roof.get_center().x, roof.get_center().z)
		for corner: Vector2 in CityBlock.CORNERS:
			var spot := Vector2(roof.get_center().x + corner.x * (roof.size.x * 0.5 - 1.4),
					roof.get_center().z + corner.y * (roof.size.z * 0.5 - 1.4))
			var pos := Vector3(spot.x, roof.end.y, spot.y)
			var too_close: bool = in_safe_zone(pos)
			for other: Vector3 in placed:
				too_close = too_close or other.distance_to(pos) < turret_spacing
			if too_close or not area.try_reserve(RoofArea.rect_around(spot, Vector2(1.8, 1.8))):
				continue
			var turret := TURRET_SCENE.instantiate() as TurretEnemy
			turret.position = pos
			var out: Vector2 = spot - center
			turret.rotation.y = atan2(-out.x, -out.y)
			add_child(turret)
			placed.append(pos)
			break


## Pomieszczenia z wyjściem drzwiami do reszty sieci: {"block", "floor", "points", "door"}.
func _network_rooms(network: PatrolNetwork) -> Array[Dictionary]:
	var rooms: Array[Dictionary] = []
	for index: int in _blocks.size():
		if index == _base_block or index == _gate_block:
			continue
		var block: CityBlock = _blocks[index]
		for storey: InteriorFloor in block.floors:
			if storey.kind != InteriorFloor.Kind.ROOM or storey.doors.size() == storey.balconies.size():
				continue
			var inside: Array[int] = []
			for id: int in network.points_near(block.mass.get_center(), block.mass.size.length() * 0.5):
				var p: Vector3 = network.get_point(id)
				if not network.is_link(id) and absf(p.y - storey.y) < 0.3 and _inside_xz(p, block.mass.grow(-0.5)):
					inside.append(id)
			if inside.size() < 6:
				continue
			# Pomieszczenie musi mieć wyjście do reszty sieci (punkt poza budynkiem osiągalny ścieżką).
			var door: Vector3 = storey.doors[0]
			for candidate: Vector3 in storey.doors:
				if not storey.balconies.has(candidate):
					door = candidate
			var outside: Vector3 = CityBlock.edge_point(block.mass, int(door.x), door.y, storey.y) \
					+ CityBlock.outward(int(door.x)) * 4.0
			var exit: int = network.nearest(outside, 6.0, 8.0)
			if exit < 0 or _inside_xz(network.get_point(exit), block.mass) \
					or network.find_path(inside[0], exit).size() < 2:
				continue
			rooms.append({"block": block, "floor": storey, "points": inside,
					"door": CityBlock.edge_point(block.mass, int(door.x), door.y, storey.y)})
	return rooms


## Strażnicy w pomieszczeniach połączonych z siecią (drzwiami z dachu albo kładką), po jednym na piętro.
## Piętra kryjówek są pomijane.
func _spawn_interior_guards(network: PatrolNetwork) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 909
	var rooms: Array[Dictionary] = []
	for room: Dictionary in _network_rooms(network):
		if not _safehouse_floors.has(room["floor"]):
			rooms.append(room)
	for k: int in range(rooms.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: Dictionary = rooms[k]
		rooms[k] = rooms[swap]
		rooms[swap] = tmp
	for k: int in mini(interior_guard_count, rooms.size()):
		var room: Dictionary = rooms[k]
		var block: CityBlock = room["block"] as CityBlock
		var storey: InteriorFloor = room["floor"] as InteriorFloor
		var points: Array[int] = room["points"] as Array[int]
		var guard := GUARD_SCENE.instantiate() as GuardEnemy
		guard.position = network.get_point(points[rng.randi() % points.size()]) + Vector3.UP * 0.05
		guard.rotation.y = rng.randf() * TAU
		guard.patrol_zone = AABB(Vector3(block.mass.position.x, storey.y - 0.5, block.mass.position.z),
				Vector3(block.mass.size.x, InteriorFloor.HEIGHT, block.mass.size.z))
		add_child(guard)
		guard.set_network(network)


## Kryjówki ruchu oporu w pomieszczeniach: od najbliższej bazy coraz dalej (kolejne progi odległości),
## co najmniej `safehouse_spacing` od siebie. Bez losowania: ta sama mapa = te same kryjówki (zapis po indeksie).
func _place_safehouses(network: PatrolNetwork) -> void:
	var count: int = mini(safehouse_count, Inventory.get_resistance().get_safehouse_count())
	var base: Vector3 = _base_center()
	var rooms: Array[Dictionary] = _network_rooms(network)
	if rooms.is_empty() or count <= 0:
		return
	var near: float = INF
	var far: float = 0.0
	for room: Dictionary in rooms:
		var d: float = _flat_distance(_room_center(room), base)
		room["distance"] = d
		near = minf(near, d)
		far = maxf(far, d)
	var chosen: Array[Dictionary] = []
	for k: int in count:
		var target: float = lerpf(near, far * 0.85, float(k) / maxf(1.0, count - 1.0))
		var best: Dictionary = {}
		var best_error: float = INF
		for room: Dictionary in rooms:
			if chosen.has(room):
				continue
			var spaced: bool = true
			for other: Dictionary in chosen:
				if _flat_distance(_room_center(room), _room_center(other)) < safehouse_spacing:
					spaced = false
			var error: float = absf((room["distance"] as float) - target)
			if spaced and error < best_error:
				best_error = error
				best = room
		if best.is_empty():
			break
		chosen.append(best)
	chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["distance"] as float) < (b["distance"] as float))
	for k: int in chosen.size():
		var room: Dictionary = chosen[k]
		var block: CityBlock = room["block"] as CityBlock
		var storey: InteriorFloor = room["floor"] as InteriorFloor
		var points: Array[int] = room["points"] as Array[int]
		var center: Vector3 = _room_center(room)
		var door: Vector3 = room["door"] as Vector3
		# Odrodzenie blisko środka, terminal jak najdalej od drzwi (i nie na punkcie odrodzenia).
		var spawn: Vector3 = network.get_point(points[0])
		var terminal: Vector3 = spawn
		for id: int in points:
			var p: Vector3 = network.get_point(id)
			if p.distance_to(center) < spawn.distance_to(center):
				spawn = p
		var far_door: float = -1.0
		for id: int in points:
			var p: Vector3 = network.get_point(id)
			if p.distance_to(spawn) >= 2.4 and p.distance_to(door) > far_door:
				far_door = p.distance_to(door)
				terminal = p
		var safehouse := Safehouse.new()
		safehouse.name = "Safehouse%d" % k
		safehouse.index = k
		safehouse.area_size = Vector3(block.mass.size.x, InteriorFloor.HEIGHT - 0.4, block.mass.size.z)
		safehouse.position = Vector3(block.mass.get_center().x, storey.y, block.mass.get_center().z)
		safehouse.spawn_point = spawn
		safehouse.terminal_point = terminal
		var face: Vector3 = spawn - terminal
		safehouse.terminal_yaw = atan2(-face.x, -face.z) + PI
		add_child(safehouse)
		_safehouse_floors.append(storey)


func _room_center(room: Dictionary) -> Vector3:
	var block: CityBlock = room["block"] as CityBlock
	var storey: InteriorFloor = room["floor"] as InteriorFloor
	return Vector3(block.mass.get_center().x, storey.y, block.mass.get_center().z)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _inside_xz(p: Vector3, box: AABB) -> bool:
	return p.x > box.position.x and p.x < box.end.x and p.z > box.position.z and p.z < box.end.z


## Stada psów na otwartych punktach sieci (z dala od bazy, od strażników i od siebie).
func _spawn_hounds(network: PatrolNetwork) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 808
	var base: Vector3 = _base_center()
	var others: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is GuardEnemy or node is TurretEnemy or node is MechEnemy:
			others.append((node as Node3D).global_position)
	var ids: Array[int] = []
	for id: int in network.point_count():
		var p: Vector3 = network.get_point(id)
		var dist: float = Vector2(p.x - base.x, p.z - base.z).length()
		if not network.is_link(id) and network.astar.get_point_connections(id).size() >= 6 \
				and dist > enemy_safe_radius + heavy_enemy_margin and dist < 170.0 and not _near_outpost(p, 25.0):
			ids.append(id)
	for k: int in range(ids.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: int = ids[k]
		ids[k] = ids[swap]
		ids[swap] = tmp
	var packs: Array[Vector3] = []
	for id: int in ids:
		if packs.size() >= hound_packs:
			break
		var p: Vector3 = network.get_point(id)
		var crowded: bool = false
		for other: Vector3 in packs:
			crowded = crowded or other.distance_to(p) < hound_pack_spacing
		for other: Vector3 in others:
			crowded = crowded or other.distance_to(p) < 12.0
		if crowded:
			continue
		packs.append(p)
		var spots: Array[int] = [id]
		for near: int in network.astar.get_point_connections(id):
			if spots.size() < hound_pack_size and not network.is_link(near):
				spots.append(near)
		for spot: int in spots:
			var hound := HOUND_SCENE.instantiate() as HoundEnemy
			hound.position = network.get_point(spot) + Vector3.UP * 0.05
			hound.rotation.y = rng.randf() * TAU
			add_child(hound)
			hound.set_network(network)


## Mechy: największe dachy poza strefą (z zapasem jak wieżyczki), z dużą liczbą punktów sieci.
## Ziarno `random_seed + 1010` miesza kolejność wśród podobnie dużych dachów.
func _spawn_mechs(network: PatrolNetwork) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1010
	var base: Vector3 = _base_center()
	var turrets: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is TurretEnemy:
			turrets.append((node as Node3D).global_position)
	var roofs: Array[AABB] = []
	var scores: Dictionary = {}
	for area: RoofArea in _enemy_areas(walkway_max_roof):
		var roof: AABB = area.walk
		var center: Vector3 = roof.get_center()
		var dist: float = Vector2(center.x - base.x, center.z - base.z).length()
		if roof.size.x >= mech_min_roof and roof.size.z >= mech_min_roof \
				and dist > enemy_safe_radius + heavy_enemy_margin + 10.0:
			roofs.append(roof)
			scores[roofs.size() - 1] = roof.size.x * roof.size.z * rng.randf_range(0.8, 1.2)
	var order: Array = scores.keys()
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return (scores[a] as float) > (scores[b] as float))
	var sorted: Array[AABB] = []
	for index: Variant in order:
		sorted.append(roofs[index as int])
	roofs = sorted
	var placed: Array[Vector3] = []
	for roof: AABB in roofs:
		if placed.size() >= mech_count:
			break
		var center := Vector3(roof.get_center().x, roof.end.y, roof.get_center().z)
		var spot: int = network.nearest(center, 6.0, 1.0)
		if spot < 0:
			continue
		var p: Vector3 = network.get_point(spot)
		var crowded: bool = false
		for other: Vector3 in placed:
			crowded = crowded or other.distance_to(p) < mech_spacing
		for turret: Vector3 in turrets:
			crowded = crowded or turret.distance_to(p) < 10.0
		if crowded:
			continue
		var points: int = 0
		for id: int in network.points_near(center, maxf(roof.size.x, roof.size.z)):
			var point: Vector3 = network.get_point(id)
			if absf(point.y - roof.end.y) < 0.6 and _inside_xz(point, roof):
				points += 1
		if points < 30:
			continue
		placed.append(p)
		var mech := MECH_SCENE.instantiate() as MechEnemy
		mech.position = p + Vector3.UP * 0.05
		# Przodem do bazy: gracz zwykle nadlatuje od tej strony.
		mech.rotation.y = atan2(-(base.x - p.x), -(base.z - p.z))
		add_child(mech)
		mech.set_network(network, roof)


## Środek budynku bazy na ziemi (kwadrat bazy może być przesunięty w komórce od szerokiej alei).
func _base_center() -> Vector3:
	var center: Vector3 = _blocks[_base_block].mass.get_center()
	return Vector3(center.x, 0.0, center.z)


## Punkt leży w strefie bez wrogów wokół bazy.
func in_safe_zone(pos: Vector3) -> bool:
	var base: Vector3 = _base_center()
	return Vector2(pos.x - base.x, pos.z - base.z).length() < enemy_safe_radius


## Dachy dla wrogów: bez bazy, dachu przed bramą i dachów, których środek leży w strefie bez wrogów.
func _enemy_areas(max_top: float, with_outposts: bool = false) -> Array[RoofArea]:
	var gate_roofs: Array[AABB] = []
	for area: RoofArea in _block_areas(_blocks[_gate_block]):
		gate_roofs.append(area.walk)
	var outpost_roofs: Array[AABB] = []
	if not with_outposts:
		for index: int in _outpost_blocks:
			outpost_roofs.append(_blocks[index].area().walk)
	var result: Array[RoofArea] = []
	for area: RoofArea in _roof_areas(max_top):
		if gate_roofs.has(area.walk) or outpost_roofs.has(area.walk) or in_safe_zone(area.walk.get_center()):
			continue
		result.append(area)
	return result


func _block_areas(block: CityBlock) -> Array[RoofArea]:
	var areas: Array[RoofArea] = [block.area()]
	for k: int in block.notches.size():
		areas.append(block.notch_area(k))
	for wing: BuildingWing in block.wings:
		areas.append(wing.area())
	return areas


## Sieć patrolowa powstaje po dwóch klatkach fizyki (kształty miasta muszą już być w przestrzeni).
func _setup_patrols() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var started: int = Time.get_ticks_msec()
	var network := PatrolNetwork.new(get_world_3d().direct_space_state)
	network.set_safe_zone(_base_center(), enemy_safe_radius)
	for area: RoofArea in _enemy_areas(walkway_max_roof, true):
		network.add_roof(area.walk)
	# Wnętrza: podłogi pomieszczeń i tuneli (ściany, rdzenie i skrzynie odpadają w sprawdzaniu fizyką).
	for index: int in _blocks.size():
		if index == _base_block or index == _gate_block:
			continue
		var mass: AABB = _blocks[index].mass
		for storey: InteriorFloor in _blocks[index].floors:
			network.add_roof(AABB(Vector3(mass.position.x, storey.y, mass.position.z), Vector3(mass.size.x, 0.0, mass.size.z)))
	var links: int = 0
	# Kładki dach–dach i do drzwi (koniec przy drzwiach doczepia się do punktów w środku budynku).
	for walk: Dictionary in walkways:
		if network.add_link(_walkway_route(walk)):
			links += 1
	for block: CityBlock in _blocks:
		for plan: Dictionary in block.wing_stairs + block.notch_stairs:
			if network.add_link(_stairs_route(plan)):
				links += 1
		# Drzwi prosto z dachu (np. ze skrzydła do wieży albo z tunelu na dach sąsiada).
		for storey: InteriorFloor in block.floors:
			for door: Vector3 in storey.doors:
				if storey.balconies.has(door):
					continue
				var edge: int = int(door.x)
				var sill: Vector3 = CityBlock.edge_point(block.mass, edge, door.y, storey.y)
				var out: Vector3 = CityBlock.outward(edge)
				if network.add_link(PackedVector3Array([sill + out * 1.2, sill - out * 1.2])):
					links += 1
	patrol_network = network
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var guard := node as GuardEnemy
		if guard != null and guard.network == null:
			guard.set_network(network)
	_spawn_outposts(network)
	_place_safehouses(network)
	_spawn_interior_guards(network)
	_place_interior_containers(network)
	_spawn_mechs(network)
	_spawn_hounds(network)
	print("Sieć patrolowa: %d punktów, %d łączy, %d ms" % [network.point_count(), links,
			Time.get_ticks_msec() - started])
	_setup_upper_city(network)
	patrol_network_ready.emit()


## Trasa po kładce dach–dach: z dachu (u stóp schodów) na pomost, przez pomost i na drugi dach.
func _walkway_route(walk: Dictionary) -> PackedVector3Array:
	var start: Vector3 = walk["start"] as Vector3
	var end: Vector3 = walk["end"] as Vector3
	var along: Vector3 = (end - start).normalized()
	var route := PackedVector3Array()
	var from_run: float = walk["from_run"] as float
	var to_run: float = walk["to_run"] as float
	route.append(_landing(start, -along, from_run, walk["from_y"] as float))
	if from_run > 0.0:
		route.append(start - along * 0.3)
	route.append(start + along * 0.5)
	route.append(end - along * 0.5)
	if to_run > 0.0:
		route.append(end + along * 0.3)
	route.append(_landing(end, along, to_run, walk["to_y"] as float))
	return route


## Punkt na dachu za końcem kładki: u stóp schodów albo tuż za krawędzią.
func _landing(edge_point: Vector3, inward: Vector3, run: float, level: float) -> Vector3:
	var p: Vector3 = edge_point + inward * (run + 0.9 if run > 0.0 else 1.2)
	p.y = level
	return p


## Trasa po schodach między poziomami dachu (skrzydła, taras w wycięciu korony).
func _stairs_route(plan: Dictionary) -> PackedVector3Array:
	var top: Vector3 = plan["top"] as Vector3
	var inward: Vector3 = plan["inward"] as Vector3
	var rise: float = plan["rise"] as float
	var run: float = RooftopKit.stairs_run(rise)
	var foot: Vector3 = top + inward * (run + 0.9)
	foot.y = top.y - rise
	return PackedVector3Array([top - inward * 1.2, top + inward * 0.3, foot])


## Wolne miejsce na strażnika: najpierw krawędź od strony bazy, potem pozostałe; Vector3.INF = brak.
func _guard_spot(area: RoofArea, start: Vector3) -> Vector3:
	var roof: AABB = area.walk
	var center: Vector3 = roof.get_center()
	var to_start := Vector3(start.x - center.x, 0.0, start.z - center.z)
	var offsets: Array[Vector3] = []
	var first := Vector3(signf(to_start.x), 0, 0) if absf(to_start.x) > absf(to_start.z) else Vector3(0, 0, signf(to_start.z))
	for dir: Vector3 in [first, -first, Vector3(first.z, 0, first.x), -Vector3(first.z, 0, first.x)]:
		for along: float in [0.0, 0.25, -0.25]:
			var side := Vector3(absf(dir.z), 0, absf(dir.x))
			offsets.append(Vector3(dir.x * roof.size.x * 0.38, 0, dir.z * roof.size.z * 0.38)
					+ Vector3(side.x * roof.size.x, 0, side.z * roof.size.z) * along)
	for offset: Vector3 in offsets:
		var p := Vector3(center.x + offset.x, roof.end.y, center.z + offset.z)
		if area.try_reserve(RoofArea.rect_around(Vector2(p.x, p.z), Vector2(1.6, 1.6))):
			return p
	return Vector3.INF


func _spawn_drones() -> void:
	# Osobne ziarno, żeby drony nie zmieniały układu miasta.
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 101
	var start: Vector3 = _base_center()
	var roofs: Array[AABB] = []
	for block: CityBlock in _blocks:
		roofs.append(block.mass)
		for wing: BuildingWing in block.wings:
			roofs.append(wing.box)
	for k: int in drone_count:
		var angle: float = TAU * (float(k) + rng.randf_range(-0.3, 0.3)) / float(drone_count)
		var dist: float = rng.randf_range(drone_min_distance, drone_max_distance)
		var pos: Vector3 = start + Vector3(sin(angle), 0.0, cos(angle)) * dist
		pos.y = rng.randf_range(drone_min_height, drone_max_height)
		# Nad budynkiem dron wisi ponad dachem (i jego nadbudówkami), a nie w jego środku.
		for building: AABB in roofs:
			var inside: bool = pos.x > building.position.x - 3.0 and pos.x < building.end.x + 3.0 \
					and pos.z > building.position.z - 3.0 and pos.z < building.end.z + 3.0
			if inside and pos.y < building.end.y + 10.0:
				pos.y = building.end.y + 12.0
		var drone := DRONE_SCENE.instantiate() as DroneEnemy
		drone.position = pos
		drone.rotation.y = atan2(-(start.x - pos.x), -(start.z - pos.z))
		add_child(drone)


## Posterunki: dachy brył (bez bazy, bramy i węzłów, nie wyżej niż kładki), dość duże na wystrój,
## w pierścieniu `outpost_min_distance`..`outpost_max_distance` od bazy, `outpost_spacing` od siebie.
## Pierwszeństwo mają dachy z kładkami (da się dojść i uciec). Ziarno `random_seed + 1313`.
func _plan_outposts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1313
	var base: Vector3 = _base_center()
	var scores: Dictionary = {}
	for index: int in _blocks.size():
		if index == _base_block or index == _gate_block:
			continue
		var block: CityBlock = _blocks[index]
		if block.is_hub() or block.mass.end.y > walkway_max_roof or not OutpostKit.fits(block.area()):
			continue
		var c: Vector3 = block.mass.get_center()
		var dist: float = Vector2(c.x - base.x, c.z - base.z).length()
		if dist < outpost_min_distance or dist > outpost_max_distance:
			continue
		var links: int = 0
		for walk: Dictionary in walkways:
			if int(walk["from"]) == index or int(walk["to"]) == index:
				links += 1
		scores[index] = rng.randf() + 0.4 * mini(links, 2)
	var order: Array = scores.keys()
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return (scores[a] as float) > (scores[b] as float))
	for key: Variant in order:
		if _outpost_blocks.size() >= outpost_count:
			break
		var center: Vector3 = _blocks[key as int].mass.get_center()
		var crowded: bool = false
		for other: int in _outpost_blocks:
			var o: Vector3 = _blocks[other].mass.get_center()
			crowded = crowded or Vector2(o.x - center.x, o.z - center.z).length() < outpost_spacing
		if not crowded:
			_outpost_blocks.append(key as int)


func _build_outpost(index: int) -> void:
	var area: RoofArea = _blocks[index].area()
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1313 + index * 7
	var plan: Dictionary = _outpost_kit.build(area, _base_center() - area.walk.get_center(), rng)
	plan["block"] = index
	_outpost_plans.append(plan)


## Górne Miasto (po zbudowaniu sieci Pustostanów, więc jej odcisk w logu się nie zmienia): wyspy sieci
## patrolowej na placach (prostokąt z chodnikami), strażnicy korporacji z `patrol_zone` = plac, drony nad
## placami i dziurami. Ziarno `random_seed + 1717`.
func _setup_upper_city(network: PatrolNetwork) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1717
	var before: int = network.point_count()
	var plazas: Array[int] = _upper_kit.plazas.duplicate()
	_shuffle_ints(plazas, rng)
	var guards: int = 0
	for index: int in plazas:
		if guards >= upper_guard_count:
			break
		var rect: Rect2 = _upper_kit.inner_rect(_upper.cells[index])
		network.add_roof(AABB(Vector3(rect.position.x, WorldPlan.UPPER_DECK - 1.0, rect.position.y),
				Vector3(rect.size.x, 1.0, rect.size.y)))
		var points: Array[int] = []
		var center := Vector3(rect.get_center().x, WorldPlan.UPPER_DECK, rect.get_center().y)
		for id: int in network.points_near(center, rect.size.length() * 0.5):
			var p: Vector3 = network.get_point(id)
			if absf(p.y - WorldPlan.UPPER_DECK) < 0.3 and rect.has_point(Vector2(p.x, p.z)):
				points.append(id)
		if points.size() < 12:
			continue
		var guard := GUARD_SCENE.instantiate() as GuardEnemy
		guard.position = network.get_point(points[rng.randi() % points.size()]) + Vector3.UP * 0.05
		guard.rotation.y = rng.randf() * TAU
		guard.patrol_zone = AABB(Vector3(rect.position.x, WorldPlan.UPPER_DECK - 0.5, rect.position.y),
				Vector3(rect.size.x, 4.0, rect.size.y))
		add_child(guard)
		guard.set_network(network)
		guards += 1
	var open: Array[int] = []
	for k: int in _upper.cells.size():
		if _upper.cells[k]["kind"] != UpperCityPlan.Kind.TOWER:
			open.append(k)
	_shuffle_ints(open, rng)
	var drones: int = mini(upper_drone_count, open.size())
	for k: int in drones:
		var rect: Rect2 = _upper.cells[open[k]]["rect"] as Rect2
		var drone := DRONE_SCENE.instantiate() as DroneEnemy
		drone.position = Vector3(rect.get_center().x, WorldPlan.UPPER_DECK + rng.randf_range(upper_drone_height.x,
				upper_drone_height.y), rect.get_center().y)
		drone.rotation.y = rng.randf() * TAU
		add_child(drone)
	print("Górne Miasto: +%d punktów sieci, %d strażników, %d dronów" % [network.point_count() - before, guards, drones])


func _shuffle_ints(values: Array[int], rng: RandomNumberGenerator) -> void:
	for k: int in range(values.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: int = values[k]
		values[k] = values[swap]
		values[swap] = tmp


## Węzły `Outpost` z załogą (po zbudowaniu sieci: strażnicy i psy chodzą po jej punktach na dachu).
func _spawn_outposts(network: PatrolNetwork) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1313
	for k: int in _outpost_plans.size():
		var plan: Dictionary = _outpost_plans[k]
		var outpost := Outpost.new()
		add_child(outpost)
		outpost.setup(outpost_data, k, _blocks[int(plan["block"])].area().walk, plan)
		outpost.spawn_garrison(plan, network, rng)
		for spot: Dictionary in plan["containers"] as Array[Dictionary]:
			var kind: StringName = OUTPOST_CONTAINERS.get(spot["kind"], &"supply_crate") as StringName
			outpost.containers.append(_add_container(kind, spot["xform"] as Transform3D))


## Punkt (xz) leży na dachu posterunku albo bliżej niż `margin` od niego.
func _near_outpost(point: Vector3, margin: float) -> bool:
	for index: int in _outpost_blocks:
		var roof: AABB = _blocks[index].area().walk
		if point.x > roof.position.x - margin and point.x < roof.end.x + margin \
				and point.z > roof.position.z - margin and point.z < roof.end.z + margin:
			return true
	return false


# --- skrzynki z łupem ---------------------------------------------------------------------------

## `rng` = własne ziarno skrzynki (domyślnie `_container_rng`; Górne Miasto i slumsy mają osobne).
func _add_container(kind: StringName, xform: Transform3D, rng: RandomNumberGenerator = null) -> LootContainer:
	var container := LootContainer.new()
	container.name = "Container_%s_%d" % [kind, get_child_count()]
	container.setup(CONTAINERS[kind] as ContainerData, (rng if rng != null else _container_rng).randi() | 1)
	container.transform = xform
	add_child(container)
	return container


func _pick_container(weights: Dictionary, rng: RandomNumberGenerator = null) -> StringName:
	var total: int = 0
	for weight: Variant in weights.values():
		total += weight as int
	var roll: int = (rng if rng != null else _container_rng).randi() % total
	for kind: Variant in weights.keys():
		roll -= weights[kind] as int
		if roll < 0:
			return kind as StringName
	return weights.keys()[0] as StringName


## Na dachach (bez posterunków i strefy bazy): wolne miejsce w `RoofArea`, przodem w jedną z 4 stron.
func _place_roof_containers() -> void:
	var areas: Array[RoofArea] = _enemy_areas(walkway_max_roof)
	for k: int in range(areas.size() - 1, 0, -1):
		var swap: int = _container_rng.randi() % (k + 1)
		var tmp: RoofArea = areas[k]
		areas[k] = areas[swap]
		areas[swap] = tmp
	var placed: int = 0
	for area: RoofArea in areas:
		if placed >= roof_containers:
			break
		var walk: AABB = area.walk.grow(-1.5)
		if walk.size.x < 2.0 or walk.size.z < 2.0:
			continue
		for attempt: int in 8:
			var p := Vector2(_container_rng.randf_range(walk.position.x, walk.end.x),
					_container_rng.randf_range(walk.position.z, walk.end.z))
			if not area.try_reserve(RoofArea.rect_around(p, Vector2(1.9, 1.9))):
				continue
			var yaw: float = float(_container_rng.randi() % 4) * PI * 0.5
			_add_container(_pick_container(ROOF_CONTAINERS),
					Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, area.walk.end.y, p.y)))
			placed += 1
			break


## Przy ścianach na ulicy, w wolnych miejscach z `StreetKit` (nie przy samej bazie).
func _place_street_containers() -> void:
	var spots: Array[Transform3D] = []
	var base: Vector3 = _base_center()
	for spot: Transform3D in _street_spots:
		if Vector2(spot.origin.x - base.x, spot.origin.z - base.z).length() > block_size:
			spots.append(spot)
	for k: int in range(spots.size() - 1, 0, -1):
		var swap: int = _container_rng.randi() % (k + 1)
		var tmp: Transform3D = spots[k]
		spots[k] = spots[swap]
		spots[swap] = tmp
	var taken: Array[Vector3] = []
	for spot: Transform3D in spots:
		if taken.size() >= street_containers:
			break
		var crowded: bool = false
		for other: Vector3 in taken:
			crowded = crowded or other.distance_to(spot.origin) < 30.0
		if crowded:
			continue
		taken.append(spot.origin)
		_add_container(_pick_container(STREET_CONTAINERS), spot)


## Górne Miasto (miejsca na placach z `UpperCityKit.spots`) i slumsy (wolne miejsca w rzędach bud,
## `SlumKit.empty_spots`), co najmniej 25–30 m od siebie. Osobne ziarno (`random_seed + 1818`).
func _place_upper_containers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1818
	_scatter_containers(_upper_kit.spots, upper_containers, 30.0, UPPER_CONTAINERS, rng)
	_scatter_containers(_slum_kit.empty_spots, slum_containers, 25.0, SLUM_CONTAINERS, rng)


## `count` skrzynek z wag `weights` w losowych miejscach z `spots`, co najmniej `spacing` od siebie.
func _scatter_containers(spots: Array[Transform3D], count: int, spacing: float, weights: Dictionary,
		rng: RandomNumberGenerator) -> void:
	var order: Array[Transform3D] = spots.duplicate()
	for k: int in range(order.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: Transform3D = order[k]
		order[k] = order[swap]
		order[swap] = tmp
	var taken: Array[Vector3] = []
	for spot: Transform3D in order:
		if taken.size() >= count:
			break
		var crowded: bool = false
		for other: Vector3 in taken:
			crowded = crowded or other.distance_to(spot.origin) < spacing
		if crowded:
			continue
		taken.append(spot.origin)
		_add_container(_pick_container(weights, rng), spot, rng)


## W pomieszczeniach na sieci (bez kryjówek): punkt przy ścianie (z osłoną), przodem do środka pokoju.
func _place_interior_containers(network: PatrolNetwork) -> void:
	var rooms: Array[Dictionary] = []
	for room: Dictionary in _network_rooms(network):
		if not _safehouse_floors.has(room["floor"]):
			rooms.append(room)
	for k: int in range(rooms.size() - 1, 0, -1):
		var swap: int = _container_rng.randi() % (k + 1)
		var tmp: Dictionary = rooms[k]
		rooms[k] = rooms[swap]
		rooms[swap] = tmp
	var placed: int = 0
	for room: Dictionary in rooms:
		if placed >= interior_containers:
			break
		var door: Vector3 = room["door"] as Vector3
		var center: Vector3 = _room_center(room)
		for id: int in room["points"] as Array[int]:
			var p: Vector3 = network.get_point(id)
			if not network.has_cover(id) or p.distance_to(door) < 4.0:
				continue
			var look: Vector3 = Vector3(center.x - p.x, 0.0, center.z - p.z).normalized()
			_add_container(_pick_container(INTERIOR_CONTAINERS),
					Transform3D(Basis(Vector3.UP, atan2(-look.x, -look.z)), p + look * 0.25))
			placed += 1
			break


func _cell_center(i: int, j: int) -> Vector3:
	var step: float = block_size + street_width
	var offset: float = (grid_size - 1) * 0.5
	return Vector3((i - offset) * step, 0.0, (j - offset) * step)


func _cell_index(cell: Vector2i) -> int:
	return cell.x * grid_size + cell.y


func _add_box(pos: Vector3, box_size: Vector3, mat: Material) -> void:
	_builder.add_box(Transform3D(Basis.IDENTITY, pos), box_size, mat)
