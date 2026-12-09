## Этап 10. Параллакс-фон верхних штолен (3 слоя): дальняя стена с устьями
## штолен, средний слой с деревянными рамами крепи, проводами и лампами, ближний
## с тёмными сталактитами и цепями. Слои движутся медленнее стен (Parallax2D),
## поэтому шахта кажется глубокой. Фон тёмный и приглушённый, чтобы герои
## и блоки читались поверх него.
## Какие слои у какого фона — data/backgrounds.json. Когда принят арт
## (картинка слоя есть в art/generated/...), слой рисуется картинкой, иначе —
## кодом-заглушкой. Лампы среднего слоя мигают и качаются от взрывов.
class_name Background
extends Node2D

const T := Palette.TILE
## Сколько копий слоя рисовать по бокам (камера может отъехать в кооперативе).
const REPEATS := 4

var layers: Array[Parallax2D] = []
var kind := ""
## Слои, которые нарисованы картинкой арта (а не заглушкой).
var art_layers := 0
var _level_size := Vector2(1280, 448)
var _mid: Node2D
var _shake := 0.0
var _time := 0.0

## Построить фон для комнаты. bg — имя фона из data/backgrounds.json.
func setup(level_size: Vector2, bg: String = "upper_adits", explosions: ExplosionSystem = null) -> void:
	z_index = -10
	_level_size = level_size
	kind = bg
	for l in layers:
		l.queue_free()
	layers.clear()
	art_layers = 0
	var all := _load_defs()
	var def: Dictionary = all.get(bg, all.get("upper_adits", {}))
	for ld in def.get("layers", []):
		_add_layer(ld)
	if explosions != null:
		explosions.exploded.connect(func(_at, r): _shake = minf(_shake + r / 40.0, 3.0))

func _load_defs() -> Dictionary:
	var path := "res://data/backgrounds.json"
	if not FileAccess.file_exists(path):
		return {"upper_adits": {"layers": [{"scroll": 0.15, "style": "far"}, {"scroll": 0.4, "style": "mid"}, {"scroll": 0.7, "style": "near"}]}}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}

func _add_layer(ld: Dictionary) -> void:
	var px := Parallax2D.new()
	var s := float(ld.get("scroll", 0.5))
	px.scroll_scale = Vector2(s, s)
	px.repeat_times = REPEATS
	var img := String(ld.get("image", ""))
	if img != "" and ResourceLoader.exists(img):
		var tex: Texture2D = load(img)
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = false
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Масштаб целый (пиксели арта — ровные квадраты): scale из data/backgrounds.json,
		# иначе — сколько нужно, чтобы закрыть комнату по высоте. Картинка — по центру комнаты.
		var need := _level_size.y + 2.0 * T
		var k := float(ld.get("scale", maxf(ceilf(need / maxf(tex.get_height(), 1.0)), 1.0)))
		spr.scale = Vector2(k, k)
		var align := String(ld.get("align", "center"))
		var y := -T - floorf((tex.get_height() * k - need) / 2.0)
		if align == "bottom":
			y = _level_size.y + T - tex.get_height() * k
		elif align == "top":
			y = -T
		spr.position = Vector2(0, y)
		var tint = ld.get("tint", null)
		if tint is Array and tint.size() >= 3:
			spr.modulate = Color(float(tint[0]), float(tint[1]), float(tint[2]))
		px.add_child(spr)
		px.repeat_size = Vector2(tex.get_width() * k, 0)
		art_layers += 1
	else:
		var drawer := _Drawer.new()
		drawer.style = String(ld.get("style", "far"))
		drawer.height = _level_size.y
		drawer.bg = self
		px.add_child(drawer)
		px.repeat_size = Vector2(drawer.pattern_width(), 0)
		if drawer.style in ["mid", "cave_far", "office_mid"]:
			_mid = drawer
	layers.append(px)
	add_child(px)

func _process(delta: float) -> void:
	_time += delta
	_shake = move_toward(_shake, 0.0, delta * 2.0)
	# Мигание и качание ламп — перерисовываем средний слой 10 раз в секунду.
	if _mid != null and fmod(_time, 0.1) < delta:
		_mid.queue_redraw()

## Рисует один слой-заглушку (узор шириной pattern_width(), повторяется).
class _Drawer extends Node2D:
	var style := "far"
	var height := 448.0
	var bg: Background

	func pattern_width() -> float:
		match style:
			"far", "cave_far", "office_far": return 640.0
			"mid", "cave_mid", "office_mid": return 512.0
		return 768.0

	func _draw() -> void:
		var w := pattern_width()
		var top := -height * 0.6 - 64.0
		var bottom := height * 1.6 + 64.0
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(style)
		match style:
			"far":
				draw_rect(Rect2(0, top, w, bottom - top), Palette.BG_FAR)
				# Пятна породы и пласты.
				for i in 40:
					var p := Vector2(rng.randf_range(0, w), rng.randf_range(top, bottom))
					draw_circle(p, rng.randf_range(10, 34), Palette.BG_FAR_ROCK)
				for i in 6:
					var y := rng.randf_range(top, bottom)
					draw_line(Vector2(0, y), Vector2(w, y + rng.randf_range(-6, 6)), Palette.BG_FAR_ROCK.lightened(0.04), 2.0)
				# Устья дальних штолен с огоньком внутри.
				for i in 3:
					var cx := 80.0 + i * 210.0 + rng.randf_range(-20, 20)
					var fy := height - T * rng.randf_range(2.0, 6.0)
					var arch := PackedVector2Array([Vector2(cx - 22, fy), Vector2(cx - 22, fy - 30)])
					for k in 9:
						var a := PI + PI * k / 8.0
						arch.append(Vector2(cx + cos(a) * 22.0, fy - 30 + sin(a) * 18.0))
					arch.append(Vector2(cx + 22, fy))
					draw_colored_polygon(arch, Palette.BG_NEAR)
					draw_circle(Vector2(cx + rng.randf_range(-6, 6), fy - 28), 2.0, Palette.BG_LAMP)
			"mid":
				var t := bg._time if bg != null else 0.0
				var sway := sin(t * 9.0) * (bg._shake if bg != null else 0.0)
				var floor_y := height - T * 2.5
				for i in 2:
					var x := 70.0 + i * 256.0
					# Рама крепи: две стойки и перекладина.
					var ftop := floor_y - T * 3.2
					draw_rect(Rect2(x - 40, ftop, 6, floor_y - ftop), Palette.BG_MID_WOOD)
					draw_rect(Rect2(x + 34, ftop, 6, floor_y - ftop), Palette.BG_MID_WOOD)
					draw_rect(Rect2(x - 46, ftop - 6, 92, 7), Palette.BG_MID_WOOD)
					# Ещё рамы выше и ниже — шахта многоэтажная.
					for k in [-1, 1]:
						var y0: float = floor_y + k * T * 5.0
						draw_rect(Rect2(x - 40, y0 - T * 3.2, 6, T * 3.2), Palette.BG_MID_WOOD.darkened(0.25))
						draw_rect(Rect2(x + 34, y0 - T * 3.2, 6, T * 3.2), Palette.BG_MID_WOOD.darkened(0.25))
						draw_rect(Rect2(x - 46, y0 - T * 3.2 - 6, 92, 7), Palette.BG_MID_WOOD.darkened(0.25))
					# Лампа на перекладине: мигает, качается от взрывов.
					var lamp := Vector2(x + sway * 4.0, ftop + 12)
					draw_line(Vector2(x, ftop), lamp, Palette.BG_MID_WOOD, 1.0)
					var on := fmod(t * (1.3 + i * 0.7) + i, 4.0) > 0.12
					if on:
						draw_circle(lamp + Vector2(0, 3), 14.0, Color(Palette.BG_LAMP, 0.10))
					draw_circle(lamp + Vector2(0, 3), 2.5, Palette.BG_LAMP if on else Palette.BG_MID)
				# Провод провисает между рамами.
				var pts := PackedVector2Array()
				for k in 17:
					var x := k * w / 16.0
					pts.append(Vector2(x, floor_y - T * 3.0 + sin(x / w * TAU * 2.0) * 10.0 + 14.0))
				draw_polyline(pts, Palette.BG_MID_WOOD.darkened(0.3), 1.0)
				# Рельсы и шпалы.
				draw_line(Vector2(0, floor_y - 2), Vector2(w, floor_y - 2), Palette.BG_MID.lightened(0.08), 2.0)
				for k in 16:
					draw_rect(Rect2(k * 32.0 + 6, floor_y, 18, 3), Palette.BG_MID_WOOD.darkened(0.2))
			"cave_far":
				# Этап 12б, грибные пещеры: тёмный свод, пятна породы и светящиеся грибочки.
				draw_rect(Rect2(0, top, w, bottom - top), Palette.BG_CAVE)
				for i in 36:
					var p := Vector2(rng.randf_range(0, w), rng.randf_range(top, bottom))
					draw_circle(p, rng.randf_range(10, 30), Palette.BG_CAVE_ROCK)
				var t := bg._time if bg != null else 0.0
				for i in 14:
					var p := Vector2(rng.randf_range(0, w), rng.randf_range(height * 0.2, height))
					var glow := 0.10 + 0.05 * sin(t * 1.5 + i)
					draw_circle(p, 9.0, Color(Palette.BG_GLOW, glow))
					draw_circle(p, 2.0, Palette.BG_GLOW.darkened(0.2))
			"cave_mid":
				# Огромные грибы-силуэты на дальнем плане.
				for i in 3:
					var x := 60.0 + i * 170.0 + rng.randf_range(-20, 20)
					var base := height - T * rng.randf_range(1.0, 3.0)
					var hgt := rng.randf_range(90, 170)
					draw_rect(Rect2(x - 7, base - hgt, 14, hgt), Palette.BG_MID)
					var cap := PackedVector2Array()
					for k in 13:
						var a := PI + PI * k / 12.0
						cap.append(Vector2(x + cos(a) * 46.0, base - hgt + sin(a) * 24.0))
					draw_colored_polygon(cap, Palette.BG_MID.lightened(0.04))
					for k in 4:
						draw_circle(Vector2(x - 30 + k * 18, base - hgt - 8 - (k % 2) * 6), 2.5, Color(Palette.BG_GLOW, 0.35))
			"office_far":
				# Этап 12в, подземные офисы: стена в панелях и ряды тёмных окон-кабинетов.
				draw_rect(Rect2(0, top, w, bottom - top), Palette.BG_OFFICE)
				for k in int((bottom - top) / 96.0) + 1:
					var y := top + k * 96.0
					draw_rect(Rect2(0, y, w, 4), Palette.BG_OFFICE_WALL)
					for i in 5:
						var x := 24.0 + i * 128.0
						draw_rect(Rect2(x, y + 22, 80, 46), Palette.BG_OFFICE_WALL)
						if rng.randf() < 0.3:
							draw_rect(Rect2(x + 4, y + 26, 72, 38), Color(Palette.BG_OFFICE_LIGHT, 0.5))
			"office_mid":
				# Лампы дневного света (одна мигает) и шкафы с папками.
				var t := bg._time if bg != null else 0.0
				var floor_y := height - T * 2.0
				for i in 2:
					var x := 60.0 + i * 256.0
					var on := i == 0 or fmod(t * 2.3, 3.0) > 0.4
					draw_rect(Rect2(x, floor_y - T * 7.0, 120, 6), Palette.BG_OFFICE_LIGHT if on else Palette.BG_OFFICE_WALL)
					if on:
						draw_rect(Rect2(x - 10, floor_y - T * 7.0 + 6, 140, 40), Color(Palette.BG_OFFICE_LIGHT, 0.08))
					# Шкаф: корпус и корешки папок.
					var cx := x + 150.0
					draw_rect(Rect2(cx, floor_y - T * 3.0, 50, T * 3.0), Palette.BG_OFFICE_WALL.lightened(0.05))
					for r in 3:
						for k in 6:
							draw_rect(Rect2(cx + 4 + k * 7, floor_y - T * 3.0 + 6 + r * 26, 5, 18), Palette.BG_OFFICE_WALL.lightened(0.12 + 0.04 * (k % 2)))
			_:
				# Ближний слой: сталактиты сверху, сталагмиты-столбы и цепи.
				for i in 7:
					var x := rng.randf_range(0, w)
					var l := rng.randf_range(20, 70)
					draw_colored_polygon(PackedVector2Array([Vector2(x - 14, -T), Vector2(x + 14, -T), Vector2(x + rng.randf_range(-4, 4), l)]), Palette.BG_NEAR)
				for i in 2:
					var x := rng.randf_range(60, w - 60)
					var y := height - T * 1.5
					draw_colored_polygon(PackedVector2Array([Vector2(x - 26, y + T), Vector2(x - 8, y - rng.randf_range(40, 90)), Vector2(x + 10, y - rng.randf_range(30, 70)), Vector2(x + 28, y + T)]), Palette.BG_NEAR)
				var cx := rng.randf_range(100, w - 100)
				for k in 10:
					draw_arc(Vector2(cx, k * 9.0), 4.0, 0, TAU, 8, Palette.BG_NEAR.lightened(0.06), 2.0)
