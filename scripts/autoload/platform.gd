extends Node
## Wykrywanie platformy (autoload: Platform).
## PC to platforma docelowa; Android służy do testów na telefonie.
## Kod gry pyta `Platform.is_mobile` zamiast sprawdzać OS samodzielnie.

## true na Androidzie/iOS albo gdy wymuszono tryb mobilny argumentem `--mobile`
## (przydatne do testowania sterowania dotykowego na PC).
var is_mobile: bool = false


func _ready() -> void:
	is_mobile = OS.has_feature("mobile") or "--mobile" in OS.get_cmdline_user_args()
	if is_mobile:
		# Na telefonie trzymamy stałe 60 FPS i nie wygaszamy ekranu podczas gry.
		Engine.max_fps = 60
		DisplayServer.screen_set_keep_on(true)
		# Tryb mobilny na PC: mysz udaje dotyk, żeby dało się klikać przyciski dotykowe.
		if not OS.has_feature("mobile"):
			Input.emulate_touch_from_mouse = true
	print("[Platform] OS=%s mobile=%s renderer=%s" % [
		OS.get_name(),
		is_mobile,
		ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"),
	])
