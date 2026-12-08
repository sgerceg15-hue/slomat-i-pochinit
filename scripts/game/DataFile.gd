## Чтение файлов данных (data/*.json). Все настройки игры, которые можно менять
## без программиста, лежат в JSON: так их легко перенести и в другой движок.
class_name DataFile
extends RefCounted

## Весь файл как словарь (пустой словарь, если файла нет или он испорчен).
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("Нет файла данных: %s" % path)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("Файл данных не читается (нужен JSON-объект): %s" % path)
		return {}
	return parsed

## Раздел файла (например, "spores" из data/caves.json).
static func section(path: String, key: String) -> Dictionary:
	var d = read(path).get(key, {})
	return d if d is Dictionary else {}
