class_name CityStyle
extends RefCounted
## Wszystkie materiały miasta w jednym miejscu (kierunek graficzny: koncepty A1/A3/F4 i baza G1/G2, GDD §5).
## Bryły i rekwizyty rzutują tekstury w świecie (`GameTextures.world_material`: ściany / góra / spód
## wg normalnej), prostokąty z UV (`CityMeshBuilder.add_quad`) dostają okładziny wnętrz, reklamy, plakaty,
## graffiti i piktogramy, a skrzynie atlas `interior/crates`. Kity (`RooftopKit`, `InteriorKit`, `BaseKit`,
## `RoofModules`) biorą materiały stąd.

## Fasady: biurowiec z pasmowymi oknami (część zabita deskami), blok mieszkalny, szklana wieża korporacji.
enum Facade { OFFICE, APARTMENT, CORPORATE }

## Odsunięcie naklejek (graffiti, plakaty, zacieki, taśmy) od lica (m).
const DECAL: float = 0.014
## Wysokość kondygnacji na fasadach = wysokość kafla fasady (m); tyle samo mają pomieszczenia.
const STOREY: float = InteriorFloor.HEIGHT
## Komórki atlasów (kolumny, wiersze).
const CRATE_CELLS := Vector2i(2, 2)
const GRAFFITI_CELLS := Vector2i(4, 2)
const PICTOGRAM_CELLS := Vector2i(4, 4)
const GRIME_CELLS := Vector2i(4, 2)
## Pasy arkusza `city/trim` (v od góry, wysokość w UV): taśmy ostrzegawcze i neony.
const TRIM_HAZARD_ORANGE := Vector2(0.316, 0.068)
const TRIM_HAZARD_YELLOW := Vector2(0.418, 0.066)
const TRIM_NEON_CYAN := Vector2(0.52, 0.018)
const TRIM_NEON_ORANGE := Vector2(0.568, 0.016)
## Długość (m) jednego powtórzenia arkusza `city/trim` w poziomie.
const TRIM_LENGTH: float = 2.0
## Indeksy komórek atlasów.
const CRATE_WHITE: int = 0
const CRATE_WHITE_HANDLE: int = 1
const CRATE_MILITARY: int = 2
const CRATE_WOOD: int = 3
const GRAFFITI_FIST: int = 0
const GRAFFITI_ANTI_CORP: int = 1
const GRAFFITI_ARROWS: int = 2
const GRAFFITI_HOOK: int = 3
const GRAFFITI_HOOD: int = 4
const GRAFFITI_TAG: int = 5
const GRAFFITI_TARGET: int = 6
const GRAFFITI_TALLY: int = 7
const GRIME_DRIPS: int = 0
const GRIME_RUST: int = 1
const GRIME_SOOT: int = 2
const GRIME_LONG_DRIPS: int = 4
const GRIME_SPLATTER: int = 5
const GRIME_BLOB: int = 6
const GRIME_MOSS: int = 7
const PICTO_MEDIC: int = 0
const PICTO_VOLTAGE: int = 1
const PICTO_STAIRS: int = 4
const PICTO_EXIT: int = 5
const PICTO_LADDER: int = 7
const PICTO_FAN: int = 9
const PICTO_EYE: int = 11
const PICTO_CORP: int = 12
const PICTO_FIST: int = 13
const PICTO_ARROW: int = 14

## Fasady: rodzaj -> warianty (odcień ścian, dach).
var facades: Dictionary = {}
## Budynek bazy z zewnątrz: biurowiec z zabitymi oknami, bez świateł.
var base_facade: ShaderMaterial
## Goły beton (ściany pomieszczeń od zewnątrz i w oknach, rdzenie, filary).
var shell: ShaderMaterial
## Okładziny pomieszczeń (UV siatki: cokół równo z podłogą), podłoga i sufit.
var interior: ShaderMaterial
## Okładziny tuneli (koryto kabli u góry, pas ostrzegawczy u dołu), podłoga i strop.
var tunnel: ShaderMaterial
## Jasny beton: attyki, schody, nadbudówki, tarasy.
var concrete: ShaderMaterial
## Beton hali bazy: ściany, kolumny, strop.
var base_concrete: ShaderMaterial
## Posadzka hali bazy: wylewka bez dziur po ściągach (fugi = szczeliny dylatacyjne) z dużymi plamami.
var base_floor: ShaderMaterial
## Rdzawa stal: pomosty, belki, rury, platformy.
var steel: ShaderMaterial
## Ciemny malowany metal: barierki, słupki, kratownice, drabiny.
var metal: ShaderMaterial
## Krata pomostów (góra) na stalowej ramie.
var grating: ShaderMaterial
var machinery: ShaderMaterial
## Pancerz rozbieranego strażnika w warsztacie bazy: porysowana jasnoszara farba z panelami.
var robot_armor: ShaderMaterial
var corrugated: ShaderMaterial
var plywood: ShaderMaterial
var crane_paint: ShaderMaterial
## Posterunki wrogów (J14): prefabrykowane moduły (jasne panele), kontener zaopatrzenia, worki z piaskiem.
var outpost_panel: ShaderMaterial
var outpost_container: ShaderMaterial
var sandbag: StandardMaterial3D
## Wiadukt kolejowy (J11): podsypka toru, pudło pociągu; czerwone lampki na słupach trakcji.
var ballast: ShaderMaterial
var train_body: StandardMaterial3D
var lamp_red: StandardMaterial3D
## Ziemia kwartałów (`RoadKit`): jezdnia, chodnik, beton zaułków i podwórek, krawężnik.
var asphalt: ShaderMaterial
var sidewalk: ShaderMaterial
var yard: ShaderMaterial
var curb: ShaderMaterial
## Oznakowanie dróg: przetarta farba (`decals/road_paint`, alpha scissor), UV w metrach / 4.
var paint_white: StandardMaterial3D
var paint_yellow: StandardMaterial3D
## Klosz latarni ulicznej.
var street_lamp: StandardMaterial3D
var crates: StandardMaterial3D
var trim: StandardMaterial3D
## Farba na posadzkach i dachach (żółte linie, oznaczenia).
var floor_paint: StandardMaterial3D
## Ciemna plandeka (banery oporu z graffiti).
var banner: StandardMaterial3D
var graffiti: StandardMaterial3D
## Zacieki, sadza i plamy (atlas `decals/grime_atlas`, przezroczyste).
var grime: StandardMaterial3D
var pictograms: StandardMaterial3D
## Świecący emblemat korporacji na wieżach (A1).
var corp_emblem: StandardMaterial3D
var mission_board: StandardMaterial3D
var billboards: Array[StandardMaterial3D] = []
var posters: Array[StandardMaterial3D] = []
var dark: StandardMaterial3D
var cable: StandardMaterial3D
var glass: StandardMaterial3D
var lamp_cyan: StandardMaterial3D
## Neon na wieżach korporacji: słabszy niż lampy, żeby tonemapper nie wybielał cyjanu.
var neon_cyan: StandardMaterial3D
var lamp_warm: StandardMaterial3D
var lamp_white: StandardMaterial3D
## Poziom ulicy (A5): budy z blachy w kilku kolorach, plandeki straganów, ciepłe okna, żarówki i ogień.
var shacks: Array[ShaderMaterial] = []
var awnings: Array[StandardMaterial3D] = []
var window_warm: StandardMaterial3D
var bulb: StandardMaterial3D
var fire: StandardMaterial3D
## Górne Miasto i slumsy pod jego płytą (`UpperCityKit`, `SlumKit`, `Lift`): płyta (jasne płyty chodnika,
## ciemny spód), brudny beton filarów i dźwigarów, jasna stal balustrad i kładek, szklane witryny sklepów,
## zieleń w donicach, winda (bez tekstur rzutowanych w świecie: jeździ).
var upper_paving: ShaderMaterial
var pillar: ShaderMaterial
var steel_light: ShaderMaterial
var planter: ShaderMaterial
var foliage: Array[ShaderMaterial] = []
var shop_glass: StandardMaterial3D
var shop_lights: Array[StandardMaterial3D] = []
var bark: StandardMaterial3D
var soil: StandardMaterial3D
var lift_paint: StandardMaterial3D
var lift_floor: StandardMaterial3D


func _init() -> void:
	_create_buildings()
	_create_kit()
	_create_decals()
	_create_upper()


## Fasada budynku wg wysokości i roli: wieże i węzły częściej szklane (korporacja), średnie biurowce,
## niskie bloki mieszkalne. `rng` = osobne ziarno stylu (układ miasta się nie zmienia).
func facade_for(block: CityBlock, rng: RandomNumberGenerator) -> ShaderMaterial:
	var top: float = block.mass.end.y
	var roll: float = rng.randf()
	var kind: Facade
	if block.is_hub() or top > 85.0:
		kind = Facade.CORPORATE if roll < 0.6 else Facade.OFFICE
	elif top > 35.0:
		kind = Facade.OFFICE if roll < 0.55 else (Facade.APARTMENT if roll < 0.9 else Facade.CORPORATE)
	else:
		kind = Facade.APARTMENT if roll < 0.6 else Facade.OFFICE
	return pick(kind, rng)


## Czy materiał to fasada wieży korporacji (neony, emblemat).
func is_corporate(mat: Material) -> bool:
	return (facades[Facade.CORPORATE] as Array).has(mat)


## Losowy wariant fasady danego rodzaju.
func pick(kind: Facade, rng: RandomNumberGenerator) -> ShaderMaterial:
	var variants: Array = facades[kind] as Array
	return variants[rng.randi() % variants.size()] as ShaderMaterial


## Liczba nieujemna z pozycji (wybór wariantu dekoracji bez zużywania losowań generatora).
static func spot_hash(pos: Vector3) -> int:
	return absi(floori(pos.x * 7.13) * 73856093 ^ floori(pos.y * 3.71) * 19349663 ^ floori(pos.z * 5.37) * 83492791)


## Jak `spot_hash`, ale z wymieszanymi bitami: do wyborów „co n-ty” (`% n`) na regularnej siatce miasta.
static func spot_mix(pos: Vector3) -> int:
	var h: int = spot_hash(pos)
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0x7fffffff
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0x7fffffff
	return h ^ (h >> 16)


## UV pasa `row` arkusza `city/trim` (np. `TRIM_HAZARD_YELLOW`) na odcinku długości `length` (m).
static func trim_uv(row: Vector2, length: float) -> Rect2:
	return Rect2(0.0, row.x, length / TRIM_LENGTH, row.y)


## UV komórki `index` atlasu o `cells` (kolumny, wiersze), wiersze od góry.
static func atlas_cell(index: int, cells: Vector2i, inset: float = 0.0) -> Rect2:
	var size := Vector2(1.0 / cells.x, 1.0 / cells.y)
	var pos := Vector2((index % cells.x) * size.x, (index / cells.x) * size.y)
	return Rect2(pos, size).grow(-inset)


func _create_buildings() -> void:
	var office: Array[ShaderMaterial] = []
	for tint: Color in [Color(0.86, 0.83, 0.79), Color(0.74, 0.76, 0.78)]:
		var roof: String = "city/paving" if office.is_empty() else "city/roof"
		var mat: ShaderMaterial = _facade("city/facade_office", Vector2(STOREY, STOREY), roof, 4.0, tint, 4.0)
		office.append(mat)
	var apartment: Array[ShaderMaterial] = []
	for tint: Color in [Color(0.88, 0.83, 0.76), Color(0.72, 0.73, 0.75)]:
		var roof: String = "city/roof" if apartment.is_empty() else "city/paving"
		apartment.append(_facade("city/facade_apartment", Vector2(STOREY, STOREY), roof, 6.0, tint, 2.0))
	var corporate: Array[ShaderMaterial] = []
	for tint: Color in [Color(0.92, 0.97, 1.0), Color(0.8, 0.86, 0.9)]:
		var mat: ShaderMaterial = _facade("city/facade_corporate", Vector2(STOREY * 0.9, STOREY), "city/roof", 6.0,
				tint, 4.0)
		mat.set_shader_parameter("side_roughness", 0.3)
		mat.set_shader_parameter("side_metallic", 0.35)
		mat.set_shader_parameter("lit_chance", 0.12)
		corporate.append(mat)
	facades[Facade.OFFICE] = office
	facades[Facade.APARTMENT] = apartment
	facades[Facade.CORPORATE] = corporate

	base_facade = _facade("city/facade_office", Vector2(STOREY, STOREY), "city/roof", 6.0, Color(0.95, 0.88, 0.78),
			4.0)
	base_facade.set_shader_parameter("lit_chance", 0.0)
	base_facade.set_shader_parameter("emission_energy", 0.0)
	base_facade.set_shader_parameter("grime_min", 0.55)
	base_facade.set_shader_parameter("streaks", 0.45)

	shell = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0))
	GameTextures.set_tints(shell, Color(0.8, 0.78, 0.75), Color(0.8, 0.78, 0.75), Color(0.66, 0.65, 0.63))
	shell.set_shader_parameter("grime_min", 0.7)
	shell.set_shader_parameter("streaks", 0.25)

	interior = GameTextures.world_material("interior/wall", Vector2(STOREY, STOREY), "interior/office_floor", 4.0,
			"interior/ceiling", 3.0)
	interior.set_shader_parameter("side_mesh_uv", true)
	interior.set_shader_parameter("ambient_occlusion", 0.55)
	interior.set_shader_parameter("macro_strength", 0.08)
	GameTextures.set_tints(interior, Color(0.95, 0.93, 0.9), Color(0.85, 0.85, 0.85), Color(0.95, 0.95, 0.95))

	tunnel = GameTextures.world_material("interior/tunnel_wall", Vector2(STOREY, STOREY), "city/concrete", 4.0,
			"city/concrete", 4.0)
	tunnel.set_shader_parameter("side_mesh_uv", true)
	tunnel.set_shader_parameter("ambient_occlusion", 0.45)
	GameTextures.set_tints(tunnel, Color(0.9, 0.9, 0.9), Color(0.7, 0.68, 0.66), Color(0.6, 0.6, 0.6))

	# Ziemia kwartałów (`RoadKit`): asfalt jezdni (bez wpieczonych linii, oznakowanie rysuje gra), chodniki
	# z płyt, beton zaułków i podwórek, jaśniejszy krawężnik.
	asphalt = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0), "city/asphalt", 9.0)
	GameTextures.set_tints(asphalt, Color(0.7, 0.7, 0.7), Color(0.8, 0.8, 0.82))
	asphalt.set_shader_parameter("macro_strength", 0.3)
	sidewalk = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0), "city/paving", 3.0)
	GameTextures.set_tints(sidewalk, Color(0.8, 0.78, 0.75), Color(0.82, 0.8, 0.77))
	sidewalk.set_shader_parameter("macro_strength", 0.28)
	yard = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0), "city/concrete_floor", 6.0)
	GameTextures.set_tints(yard, Color(0.7, 0.68, 0.66), Color(0.62, 0.6, 0.58))
	yard.set_shader_parameter("macro_strength", 0.42)
	yard.set_shader_parameter("macro_scale", 11.0)
	curb = GameTextures.world_material("city/concrete", Vector2(2.0, 2.0))
	GameTextures.set_tints(curb, Color(0.78, 0.77, 0.75), Color(0.86, 0.85, 0.83))


func _create_kit() -> void:
	concrete = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0))
	GameTextures.set_tints(concrete, Color(0.84, 0.82, 0.79), Color(0.86, 0.84, 0.81), Color(0.7, 0.69, 0.67))
	concrete.set_shader_parameter("streaks", 0.25)
	base_concrete = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0), "city/concrete_floor", 6.0)
	GameTextures.set_tints(base_concrete, Color(0.84, 0.82, 0.79), Color(0.66, 0.65, 0.63), Color(0.62, 0.61, 0.6))
	base_concrete.set_shader_parameter("macro_strength", 0.22)
	base_concrete.set_shader_parameter("streaks", 0.3)
	base_concrete.set_shader_parameter("ambient_occlusion", 0.6)
	base_floor = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0), "city/concrete_floor", 8.0)
	GameTextures.set_tints(base_floor, Color(0.84, 0.82, 0.79), Color(0.62, 0.61, 0.6))
	base_floor.set_shader_parameter("macro_strength", 0.38)
	base_floor.set_shader_parameter("macro_scale", 9.0)
	base_floor.set_shader_parameter("top_roughness", 0.72)
	base_floor.set_shader_parameter("ambient_occlusion", 0.6)

	steel = GameTextures.world_material("city/steel", Vector2(2.0, 2.0))
	GameTextures.set_tints(steel, Color(0.62, 0.5, 0.42), Color(0.6, 0.5, 0.43), Color(0.45, 0.4, 0.36))
	_surface(steel, 0.65, 0.45)
	metal = GameTextures.world_material("city/steel", Vector2(1.5, 1.5))
	GameTextures.set_tints(metal, Color(0.3, 0.31, 0.33), Color(0.32, 0.33, 0.35), Color(0.25, 0.25, 0.27))
	_surface(metal, 0.55, 0.6)
	grating = GameTextures.world_material("city/steel", Vector2(2.0, 2.0), "city/grating", 1.5)
	GameTextures.set_tints(grating, Color(0.55, 0.45, 0.38), Color(0.78, 0.62, 0.5), Color(0.4, 0.35, 0.3))
	_surface(grating, 0.6, 0.5)
	machinery = GameTextures.world_material("city/machinery", Vector2(2.0, 2.0), "city/steel", 2.0)
	GameTextures.set_tints(machinery, Color(0.88, 0.88, 0.86), Color(0.7, 0.7, 0.7))
	_surface(machinery, 0.55, 0.3)
	robot_armor = GameTextures.world_material("city/machinery", Vector2(0.7, 0.7), "city/machinery", 0.7)
	GameTextures.set_tints(robot_armor, Color(0.72, 0.74, 0.78), Color(0.76, 0.78, 0.82), Color(0.55, 0.57, 0.6))
	_surface(robot_armor, 0.5, 0.3)
	robot_armor.set_shader_parameter("macro_strength", 0.0)
	corrugated = GameTextures.world_material("city/corrugated", Vector2(2.5, 2.5), "city/steel", 2.0)
	GameTextures.set_tints(corrugated, Color(0.78, 0.74, 0.68), Color(0.6, 0.58, 0.55))
	_surface(corrugated, 0.6, 0.35)
	plywood = GameTextures.world_material("base/plywood", Vector2(2.4, 2.4))
	GameTextures.set_tints(plywood, Color(0.92, 0.86, 0.78), Color(0.92, 0.86, 0.78), Color(0.8, 0.75, 0.68))
	crane_paint = GameTextures.world_material("city/steel", Vector2(2.0, 2.0))
	GameTextures.set_tints(crane_paint, Color(1.0, 0.68, 0.18), Color(1.0, 0.68, 0.18), Color(0.7, 0.48, 0.14))
	_surface(crane_paint, 0.5, 0.2)
	outpost_panel = GameTextures.world_material("city/machinery", Vector2(2.0, 2.0), "city/steel", 2.0)
	GameTextures.set_tints(outpost_panel, Color(0.9, 0.92, 0.94), Color(0.72, 0.74, 0.76), Color(0.6, 0.62, 0.64))
	_surface(outpost_panel, 0.45, 0.25)
	outpost_panel.set_shader_parameter("grime_min", 0.7)
	ballast = GameTextures.world_material("city/concrete", Vector2(2.0, 2.0), "city/concrete_floor", 2.0)
	GameTextures.set_tints(ballast, Color(0.42, 0.38, 0.34), Color(0.36, 0.33, 0.3), Color(0.3, 0.28, 0.26))
	_surface(ballast, 0.95, 0.0)
	outpost_container = GameTextures.world_material("city/corrugated", Vector2(2.5, 2.5), "city/steel", 2.0)
	GameTextures.set_tints(outpost_container, Color(0.84, 0.86, 0.88), Color(0.64, 0.66, 0.68),
			Color(0.55, 0.57, 0.6))
	_surface(outpost_container, 0.55, 0.3)

	dark = _plain(Color(0.12, 0.12, 0.13), 0.8, 0.2)
	sandbag = _plain(Color(0.52, 0.47, 0.36), 0.95, 0.0)
	cable = _plain(Color(0.08, 0.08, 0.09), 0.9, 0.0)
	glass = _plain(Color(0.55, 0.75, 0.8, 0.35), 0.1, 0.3)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lamp_cyan = _glow(Color(0.2, 0.9, 1.0), 3.0)
	neon_cyan = _glow(Color(0.05, 0.75, 1.0), 1.5)
	lamp_warm = _glow(Color(1.0, 0.5, 0.15), 3.0)
	lamp_white = _glow(Color(0.85, 0.9, 1.0), 3.0)
	lamp_red = _glow(Color(1.0, 0.12, 0.08), 3.0)
	# Pociąg jeździ: bez tekstur rzutowanych w świecie (pływałyby po pudle).
	train_body = _plain(Color(0.74, 0.75, 0.77), 0.4, 0.45)
	street_lamp = _glow(Color(1.0, 0.86, 0.66), 1.6)
	window_warm = _glow(Color(1.0, 0.6, 0.28), 1.3)
	bulb = _glow(Color(1.0, 0.66, 0.3), 2.0)
	fire = _glow(Color(1.0, 0.45, 0.12), 3.2)
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Budy (A5): rdza jasna i ciemna, niebieska i szarobeżowa blacha (dach = rdzawa stal).
	for tint: Color in [Color(0.8, 0.55, 0.38), Color(0.6, 0.42, 0.32), Color(0.45, 0.53, 0.66),
			Color(0.74, 0.7, 0.62)]:
		var shack: ShaderMaterial = GameTextures.world_material("city/corrugated", Vector2(2.0, 2.0), "city/steel",
				2.0)
		GameTextures.set_tints(shack, tint, Color(0.6, 0.5, 0.42), tint * 0.7)
		_surface(shack, 0.62, 0.35)
		shack.set_shader_parameter("grime_min", 0.5)
		shack.set_shader_parameter("grime_height", 1.6)
		shacks.append(shack)


func _create_upper() -> void:
	upper_paving = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0), "city/paving", 3.0, "city/concrete",
			5.0)
	GameTextures.set_tints(upper_paving, Color(0.8, 0.79, 0.77), Color(0.93, 0.91, 0.88), Color(0.52, 0.51, 0.49))
	upper_paving.set_shader_parameter("macro_strength", 0.16)
	upper_paving.set_shader_parameter("streaks", 0.45)
	pillar = GameTextures.world_material("city/concrete", Vector2(4.0, 4.0))
	GameTextures.set_tints(pillar, Color(0.68, 0.66, 0.63), Color(0.62, 0.6, 0.58), Color(0.5, 0.49, 0.47))
	pillar.set_shader_parameter("grime_min", 0.42)
	pillar.set_shader_parameter("grime_height", 10.0)
	pillar.set_shader_parameter("streaks", 0.65)
	pillar.set_shader_parameter("macro_strength", 0.3)
	steel_light = GameTextures.world_material("city/steel", Vector2(1.5, 1.5))
	GameTextures.set_tints(steel_light, Color(0.8, 0.82, 0.84), Color(0.84, 0.86, 0.88), Color(0.66, 0.68, 0.7))
	_surface(steel_light, 0.35, 0.65)
	planter = GameTextures.world_material("city/concrete", Vector2(2.0, 2.0))
	GameTextures.set_tints(planter, Color(0.88, 0.87, 0.84), Color(0.9, 0.89, 0.86), Color(0.7, 0.69, 0.67))
	# Korony drzew: beton przyciemniony na zielono daje plamistą fakturę liści (bez osobnej tekstury).
	for tint: Color in [Color(0.36, 0.52, 0.24), Color(0.27, 0.42, 0.21), Color(0.46, 0.55, 0.26)]:
		var leaves: ShaderMaterial = GameTextures.world_material("city/concrete", Vector2(1.2, 1.2))
		GameTextures.set_tints(leaves, tint, tint * 1.1, tint * 0.6)
		leaves.set_shader_parameter("macro_strength", 0.55)
		leaves.set_shader_parameter("macro_scale", 3.0)
		foliage.append(leaves)
	shop_glass = _plain(Color(0.1, 0.13, 0.16), 0.1, 0.7)
	for color: Color in [Color(1.0, 0.82, 0.6), Color(0.85, 0.93, 1.0), Color(1.0, 0.7, 0.45)]:
		shop_lights.append(_glow(color, 1.1))
	bark = _plain(Color(0.27, 0.21, 0.16), 0.9, 0.0)
	soil = _plain(Color(0.19, 0.15, 0.11), 0.95, 0.0)
	lift_paint = _plain(Color(1.0, 0.68, 0.18), 0.5, 0.2)
	lift_floor = _plain(Color(0.26, 0.27, 0.28), 0.6, 0.6)


func _create_decals() -> void:
	crates = _uv_material("interior/crates.jpg")
	trim = _uv_material("city/trim.jpg")
	var trim_normal: Texture2D = GameTextures.get_texture("city/trim_n.jpg")
	if trim_normal != null:
		trim.normal_enabled = true
		trim.normal_texture = trim_normal
	# Farba na posadzce: wylewka × żółty (przetarcia i plamy z tekstury), UV w metrach.
	floor_paint = _uv_material("city/concrete_floor.jpg")
	floor_paint.albedo_color = Color(1.45, 1.08, 0.3)
	floor_paint.uv1_scale = Vector3(0.25, 0.25, 1.0)
	banner = _uv_material("base/tarp.jpg")
	banner.albedo_color = Color(0.3, 0.32, 0.26)
	banner.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Plandeki straganów: pomarańczowa, turkusowa, czerwona, oliwkowa.
	for tint: Color in [Color(1.15, 0.6, 0.25), Color(0.35, 0.75, 0.75), Color(0.95, 0.32, 0.25),
			Color(0.62, 0.66, 0.4)]:
		var awning: StandardMaterial3D = _uv_material("base/tarp.jpg")
		awning.albedo_color = tint
		awning.cull_mode = BaseMaterial3D.CULL_DISABLED
		awnings.append(awning)
	graffiti = _uv_material("decals/graffiti_atlas.png")
	graffiti.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	graffiti.roughness = 0.9
	grime = _uv_material("decals/grime_atlas.png")
	grime.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grime.roughness = 0.95
	paint_white = _paint(Color(0.92, 0.92, 0.88))
	paint_yellow = _paint(Color(1.0, 0.74, 0.2))
	pictograms = _uv_material("decals/pictograms.jpg")
	corp_emblem = _uv_material("decals/corp_emblem.png")
	corp_emblem.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	corp_emblem.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	corp_emblem.albedo_color = Color(0.95, 0.95, 0.95)
	mission_board = _uv_material("base/mission_board.jpg")
	for k: int in 4:
		var board: StandardMaterial3D = _uv_material("city/billboard_%d.jpg" % (k + 1))
		board.emission_enabled = true
		board.emission_texture = board.albedo_texture
		board.emission_energy_multiplier = 1.4
		board.roughness = 0.35
		billboards.append(board)
	for k: int in 6:
		posters.append(_uv_material("city/poster_%d.jpg" % (k + 1)))


func _facade(side: String, tile: Vector2, roof: String, roof_tile: float, tint: Color,
		columns: float) -> ShaderMaterial:
	var mat: ShaderMaterial = GameTextures.world_material(side, tile, roof, roof_tile, "city/concrete", 4.0)
	GameTextures.set_tints(mat, tint, Color(0.86, 0.85, 0.83), Color(0.66, 0.65, 0.63))
	mat.set_shader_parameter("window_columns", columns)
	mat.set_shader_parameter("lit_chance", 0.2)
	mat.set_shader_parameter("emission_energy", 0.55)
	mat.set_shader_parameter("grime_min", 0.62)
	mat.set_shader_parameter("grime_height", 14.0)
	mat.set_shader_parameter("macro_strength", 0.16)
	mat.set_shader_parameter("streaks", 0.3)
	return mat


func _surface(mat: ShaderMaterial, roughness: float, metallic: float) -> void:
	for prefix: String in ["side", "top"]:
		mat.set_shader_parameter(prefix + "_roughness", roughness)
		mat.set_shader_parameter(prefix + "_metallic", metallic)
	mat.set_shader_parameter("bottom_roughness", roughness)


## Materiał z UV siatki (prostokąty `add_quad`): tekstura raz na prostokąt albo komórkę atlasu.
func _uv_material(path: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = GameTextures.get_texture(path)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.8
	return mat


## Farba na asfalcie: przetarcia z alfy tekstury (alpha scissor działa też na telefonie).
func _paint(color: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _uv_material("decals/road_paint.png")
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.roughness = 0.75
	return mat


func _plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := _plain(color, 0.5, 0.0)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
