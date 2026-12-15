extends Node3D
## Scena startowa (placeholder). Zostanie zastąpiona menu / pierwszym poziomem
## po ustaleniu design docu.

@onready var _label: Label = $UI/InfoLabel


func _ready() -> void:
	_label.text = "Vertex %s\nGodot %s\n%s" % [
		ProjectSettings.get_setting("application/config/version"),
		Engine.get_version_info().string,
		"MOBILE" if Platform.is_mobile else "PC",
	]


func _process(delta: float) -> void:
	$Cube.rotate_y(delta * 0.8)
