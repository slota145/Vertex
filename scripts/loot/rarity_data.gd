class_name RarityData
extends Resource
## Rzadkość modułu: ile cech i jak mocne.

@export var id: StringName = &""
@export var display_name: String = ""
@export var color: Color = Color.WHITE
@export var affix_count: int = 1
## Waga przy losowaniu (większa = częściej).
@export var weight: float = 1.0
## Zakres jakości 0..1: gdzie w przedziale min..max cechy wypada wylosowana wartość.
@export var quality_min: float = 0.0
@export var quality_max: float = 0.5
