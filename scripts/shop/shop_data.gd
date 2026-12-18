class_name ShopData
extends Resource
## Oferta i ceny handlarza w bazie, zapas amunicji. Jedna instancja: `resources/shop/shop.tres`.

@export_group("Ammo")
## Zapas amunicji karabinu na start gry i bazowy limit (ulepszenia podnoszą limit).
@export var start_ammo: int = 180
@export var base_ammo_cap: int = 360
@export var ammo_pack_size: int = 30
@export var ammo_pack_price: int = 20
## Naboje do strzelby (osobny zapas).
@export var start_shells: int = 24
@export var base_shell_cap: int = 48
@export var shell_pack_size: int = 8
@export var shell_pack_price: int = 24
## Naboje do SR-9 (osobny zapas, mały i drogi).
@export var start_sniper_ammo: int = 10
@export var base_sniper_cap: int = 25
@export var sniper_pack_size: int = 5
@export var sniper_pack_price: int = 30

@export_group("Consumables")
@export var medkit_price: int = 40
@export var medkit_heal: float = 50.0
@export var gas_can_price: int = 30
## Ile apteczek i kanistrów można mieć naraz (każdego).
@export var max_consumables: int = 3

@export_group("Modules")
## Ile modułów na sprzedaż (oferta losowana od nowa po każdej dostawie łupu do bazy).
@export var offer_size: int = 4
@export var offer_min_rarity: StringName = &"uncommon"
## Ceny kupna i skupu modułów wg id rzadkości.
@export var mod_prices: Dictionary = {"common": 50, "uncommon": 120, "rare": 260, "legendary": 600}
@export var mod_sell_prices: Dictionary = {"common": 10, "uncommon": 25, "rare": 60, "legendary": 150}
@export var scrap_sell_price: int = 2

@export_group("Upgrades")
@export var upgrades: Array[ShopUpgradeData] = []

@export_group("Weapons")
## Bronie kupowane raz, na stałe (reszta jest od startu).
@export var weapons: Array[ShopWeaponData] = []


func get_mod_price(mod: ModItem) -> int:
	return int(mod_prices.get(String(mod.rarity.id), 100))


func get_sell_price(mod: ModItem) -> int:
	return int(mod_sell_prices.get(String(mod.rarity.id), 10))


## Cena uzupełnienia `missing` naboi (ta sama stawka za nabój co w paczce, w górę).
func get_ammo_price(missing: int) -> int:
	return ceili(float(missing) * ammo_pack_price / ammo_pack_size)


## Cena uzupełnienia `missing` naboi do strzelby.
func get_shell_price(missing: int) -> int:
	return ceili(float(missing) * shell_pack_price / shell_pack_size)


## Cena uzupełnienia `missing` naboi do SR-9.
func get_sniper_price(missing: int) -> int:
	return ceili(float(missing) * sniper_pack_price / sniper_pack_size)


func get_weapon(kind: StringName) -> ShopWeaponData:
	for weapon: ShopWeaponData in weapons:
		if weapon.kind == kind:
			return weapon
	return null


func get_upgrade(id: StringName) -> ShopUpgradeData:
	for upgrade: ShopUpgradeData in upgrades:
		if upgrade.id == id:
			return upgrade
	return null
