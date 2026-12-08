## Этап 15. Настройки игрока: громкость (общая, музыка, звуки) и полный экран.
## Значения по умолчанию — data/ui.json (раздел settings.defaults), сохранённые —
## user://settings.json (на Windows: %APPDATA%/Godot/app_userdata/Сломать и починить/).
## Громкость действует через шины звука Godot: Master, Music, Sfx (создаются здесь,
## если их нет). Звуки игры (SfxBank) играют в шину Sfx, музыка — в Music.
class_name Settings
extends RefCounted

const UI_FILE := "res://data/ui.json"
const SAVE_PATH := "user://settings.json"
const BUSES := {"master": "Master", "music": "Music", "sfx": "Sfx"}

static var values := {}
static var _loaded := false

## Загрузить (один раз) и применить.
static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	values = DataFile.section(UI_FILE, "settings").get("defaults", {}).duplicate()
	if values.is_empty():
		values = {"master": 0.8, "music": 0.6, "sfx": 0.8, "fullscreen": false}
	if FileAccess.file_exists(SAVE_PATH):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if saved is Dictionary:
			for k in saved:
				if values.has(k):
					values[k] = saved[k]
	apply()

static func get_value(key: String):
	ensure()
	return values.get(key)

static func set_value(key: String, v) -> void:
	ensure()
	if v is float:
		v = clampf(snappedf(v, 0.01), 0.0, 1.0)
	values[key] = v
	apply()
	save()

static func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(values, "\t"))

## Шины звука и окно.
static func apply() -> void:
	for key in BUSES:
		var idx := bus_index(BUSES[key])
		var v := float(values.get(key, 1.0))
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(idx, v <= 0.001)
	if DisplayServer.get_name() != "headless":
		var full := bool(values.get("fullscreen", false))
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want and (full or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)

## Номер шины по имени; нет такой — создаётся (вывод в Master).
static func bus_index(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
	return idx
