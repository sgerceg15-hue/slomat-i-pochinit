## Тексты игры из data/strings_ru.json (в коде строк нет).
class_name Strings
extends RefCounted

const PATH := "res://data/strings_ru.json"
static var _data := {}

static func get_text(key: String) -> String:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return str(_data.get(key, key))
