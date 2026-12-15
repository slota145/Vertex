class_name WeaponData
extends Resource
## Statystyki broni palnej. Ulepszenia i mody będą modyfikować kopię tego zasobu.

@export var display_name: String = "AR-7"
@export var damage: float = 14.0
@export var fire_rate_rpm: float = 620.0
@export var automatic: bool = true
@export var magazine_size: int = 30
@export var reserve_ammo: int = 180
@export var reload_time: float = 1.5
@export var max_range: float = 220.0
## Siła wybicia odstrzelonych części.
@export var impact_force: float = 4.0

@export_group("Spread")
@export var base_spread_deg: float = 0.3
@export var spread_per_shot_deg: float = 0.32
@export var max_spread_deg: float = 3.5
@export var spread_recovery_deg: float = 9.0
@export var ads_spread_mult: float = 0.35

@export_group("Recoil")
@export var recoil_pitch_deg: float = 0.85
@export var recoil_yaw_deg: float = 0.3
## Jaka część odrzutu sama wraca (reszta zostaje jako podbicie celownika).
@export var recoil_recovery: float = 0.7
@export var viewmodel_kick: float = 0.045
@export var ads_recoil_mult: float = 0.6

@export_group("Feel")
@export var shake_per_shot: float = 0.09
@export var ads_fov_mult: float = 0.72
## Mnożnik czułości rozglądania podczas celowania.
@export var ads_sensitivity_mult: float = 0.7
