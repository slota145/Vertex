extends Node
## Ładuje każdy skrypt .gd w projekcie, żeby walidacja złapała błędy parsowania także w skryptach,
## których gra nie ładuje przy starcie (narzędzia, testy). Uruchamia to tools/validate.sh.

const SKIP: Array[String] = ["res://.godot", "res://addons", "res://build"]


func _ready() -> void:
	var failed: int = 0
	var scripts: Array[String] = []
	_collect("res://", scripts)
	for path: String in scripts:
		var script := load(path) as Script
		if script == null or not script.can_instantiate() and not script.is_abstract():
			failed += 1
			printerr("Failed to load script: ", path)
	print("Sprawdzone skrypty: %d, błędne: %d" % [scripts.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)


func _collect(dir_path: String, out: Array[String]) -> void:
	if SKIP.has(dir_path.trim_suffix("/")):
		return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			out.append(dir_path.path_join(file))
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
