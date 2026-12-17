class_name PsiData
extends Resource
## Psi-energia i aktywne zdolności psioniki (liczby niezależne od poziomu perku).
## Jedna instancja: `resources/skills/psi.tres`. Poziom perku daje mnożnik / wartość z `SkillData.values`.

@export_group("Energy")
@export var max_energy: float = 100.0
## Odnowa na sekundę (po `regen_delay` od użycia zdolności).
@export var regen_rate: float = 7.0
@export var regen_delay: float = 1.0
## Energia za zniszczoną maszynę.
@export var kill_bonus: float = 15.0

@export_group("Push")
## Psi-pchnięcie: koszt, odnowienie, zasięg i siła przy mnożniku 1 (perk mnoży zasięg i siłę).
@export var push_cost: float = 35.0
@export var push_cooldown: float = 1.5
@export var push_range: float = 8.0
@export var push_cone_deg: float = 80.0
@export var push_force: float = 15.0
@export var push_lift: float = 4.5
@export var push_stun: float = 1.2
@export var push_damage: float = 10.0

@export_group("Antigravity jump")
## Skok antygrawitacyjny: koszt i odnowienie (prędkość w górę z perku).
@export var jump_cost: float = 30.0
@export var jump_cooldown: float = 2.0

@export_group("Telekinesis")
## Telekineza (trzymanie przycisku): koszt chwytu, zużycie na sekundę, najdłuższe trzymanie, odnowienie po rzucie.
## Prędkość rzutu daje poziom perku. Cel: najbliżej celownika w stożku `tk_aim_cone_deg`, widoczny, do `tk_range` m.
@export var tk_cost: float = 20.0
@export var tk_drain: float = 12.0
@export var tk_max_time: float = 4.0
@export var tk_cooldown: float = 2.5
@export var tk_range: float = 25.0
@export var tk_aim_cone_deg: float = 12.0
## Wróg wisi tyle metrów przed kamerą (trochę wyżej).
@export var tk_hold_distance: float = 4.5
@export var tk_hold_lift: float = 0.6
## Oszołomienie po rzucie (wróg leci bez AI) i obrażenia uderzenia za każdy m/s.
@export var tk_stun: float = 1.6
@export var tk_impact_per_speed: float = 2.2
## Wrogowie o takiej odporności na odrzut są za ciężcy (mech 0,75, wieżyczka i nadajnik 1).
@export var tk_max_resist: float = 0.5

@export_group("Decoy")
## Wabik: koszt, odnowienie, zasięg postawienia (tam, gdzie patrzy gracz), zdrowie i zasięg przyciągania.
## Czas trwania daje poziom perku.
@export var decoy_cost: float = 40.0
@export var decoy_cooldown: float = 8.0
@export var decoy_place_range: float = 18.0
@export var decoy_health: float = 80.0
@export var decoy_attract_range: float = 35.0

@export_group("Barrier")
## Bariera kinetyczna (trzymanie przycisku): półkula przed graczem łapie pociski z przodu.
## Po puszczeniu wracają do strzelców; mnożnik obrażeń daje poziom perku.
@export var barrier_cost: float = 15.0
@export var barrier_drain: float = 10.0
@export var barrier_max_time: float = 5.0
@export var barrier_cooldown: float = 4.0
@export var barrier_radius: float = 1.9
@export var barrier_arc_deg: float = 150.0
@export var barrier_max_shots: int = 24

@export_group("Black hole")
## Czarna dziura: koszt, odnowienie, zasięg postawienia (tam, gdzie patrzy gracz), czas trwania.
## Promień daje poziom perku. Wrogowie w promieniu lecą do środka i wiszą w powietrzu (bez AI),
## co `bh_tick` dostają obrażenia; na koniec wybuch rozrzuca ich na zewnątrz.
@export var bh_cost: float = 45.0
@export var bh_cooldown: float = 12.0
@export var bh_range: float = 30.0
@export var bh_duration: float = 3.0
@export var bh_pull_speed: float = 11.0
@export var bh_dps: float = 14.0
@export var bh_tick: float = 0.5
@export var bh_burst_damage: float = 25.0
@export var bh_burst_force: float = 12.0
@export var bh_burst_stun: float = 1.2

@export_group("Hijack")
## Przejęcie maszyny (wieżyczka albo dron pod celownikiem): koszt, odnowienie, zasięg i stożek celowania.
## Czas przejęcia daje poziom perku. Przejęta strzela do innych wrogów z mnożnikiem obrażeń, a na koniec
## wybucha (obrażenia i promień), raniąc wrogów obok.
@export var hijack_cost: float = 50.0
@export var hijack_cooldown: float = 15.0
@export var hijack_range: float = 35.0
@export var hijack_aim_cone_deg: float = 12.0
@export var hijack_damage_mult: float = 3.0
@export var hijack_blast_damage: float = 60.0
@export var hijack_blast_radius: float = 6.0

@export_group("Gravity walk")
## Zakrzywienie grawitacji: koszt i odnowienie (liczone od użycia); czas działania daje poziom perku.
@export var gravity_cost: float = 40.0
@export var gravity_cooldown: float = 14.0
