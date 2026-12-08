## Этап 8 (docs/GDD.md, разделы 4 и 7G). Красота цепной реакции — то, ради чего
## её снимают на видео. Слушает ExplosionSystem.chain_link и показывает:
##   - над каждым звеном начиная со второго — номер «×2», «×3»... (цифры можно);
##   - тряску камеры, которая растёт с каждым звеном;
##   - на пике (последний взрыв цепочки от 3 звеньев): замедление времени на 0,1 с,
##     белую вспышку на весь экран и большое облако пыли;
##   - цепочка от 5 звеньев: бонус — конфетти и фанфары из лифтовой музыки.
class_name ChainReaction
extends Node2D

## Бонус за длинную цепочку (для гэгов: герои радуются).
signal bonus(count: int, at: Vector2)

## С какого звена на пике замедление, вспышка и облако пыли.
const PEAK_MIN := 3
## С какого звена конфетти и фанфары.
const BONUS_MIN := 5
## Замедление: во сколько раз медленнее и сколько длится (настоящие секунды).
const SLOW_SCALE := 0.2
const SLOW_TIME := 0.1

var camera: SharedCamera
## Все звенья: [{id, count, peak, time}] (для автотестов).
var links: Array = []
var bonuses := 0
var slowmos := 0
## Самая длинная цепочка за комнату.
var best := 0

var _popups: Array = []   # {at, text, t}
var _clouds: Array = []   # {at, t, puffs}
var _slow_until_ms := -1
var _flash: ColorRect
var _flash_left := 0.0
var _sfx: SfxBank
var _time := 0.0
var _was_busy := false

func setup(ex: ExplosionSystem, cam: SharedCamera) -> void:
	camera = cam
	z_index = 9
	ex.chain_link.connect(on_link)
	_sfx = SfxBank.new().setup(["fanfare", "clap"], -6.0)
	add_child(_sfx)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 0.92, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_flash)

func on_link(id: int, count: int, at: Vector2, peak: bool) -> void:
	links.append({"id": id, "count": count, "peak": peak, "time": _time})
	if count < 2:
		return
	best = maxi(best, count)
	_popups.append({"at": at + Vector2(0, -36), "text": "×%d" % count, "t": 0.0, "big": count >= BONUS_MIN})
	if camera != null:
		camera.shake(1.0 + 0.6 * count)
	if not peak or count < PEAK_MIN:
		return
	_slow_motion()
	_flash_left = 0.18
	_clouds.append({"at": at, "t": 0.0, "puffs": _make_puffs(14)})
	if count >= BONUS_MIN:
		bonuses += 1
		for i in 3:
			GagFx.spawn(get_parent(), "confetti", at + Vector2((i - 1) * 48.0, -20.0 - 10.0 * (i % 2)), 1.0)
		_sfx.play("fanfare")
		_sfx.play("clap", 0.9)
		bonus.emit(count, at)

func _slow_motion() -> void:
	slowmos += 1
	Engine.time_scale = SLOW_SCALE
	_slow_until_ms = Time.get_ticks_msec() + int(SLOW_TIME * 1000.0)

func _make_puffs(n: int) -> Array:
	var out := []
	for i in n:
		var a := TAU * i / n + randf_range(-0.2, 0.2)
		out.append(Vector3(cos(a), sin(a) * 0.6, randf_range(12.0, 24.0)))
	return out

func _process(delta: float) -> void:
	# Замедление считаем по настоящим часам: игровое время само замедлено.
	if _slow_until_ms >= 0 and Time.get_ticks_msec() >= _slow_until_ms:
		_slow_until_ms = -1
		Engine.time_scale = 1.0
	_time += delta
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
	_flash.color.a = 0.55 * _flash_left / 0.18
	for p in _popups:
		p.t += delta
	_popups = _popups.filter(func(p): return p.t < 1.0)
	for c in _clouds:
		c.t += delta
	_clouds = _clouds.filter(func(c): return c.t < 2.2)
	var busy := not _popups.is_empty() or not _clouds.is_empty()
	if busy or _was_busy:
		queue_redraw()   # ещё раз после последнего кадра — стереть остатки
	_was_busy = busy

func _exit_tree() -> void:
	# Комнату перезапустили посреди замедления — время должно идти нормально.
	if _slow_until_ms >= 0:
		Engine.time_scale = 1.0

func is_slow() -> bool:
	return _slow_until_ms >= 0

func _draw() -> void:
	for c in _clouds:
		var k: float = c.t / 2.2
		var dust := Palette.DUST
		dust.a = 0.7 * (1.0 - k)
		for p in c.puffs:
			var pos := Vector2(p.x, p.y) * (40.0 + 90.0 * sqrt(k)) + Vector2(0, -20.0 * k)
			draw_circle(c.at + pos, p.z * (0.8 + k), dust)
	var font := ThemeDB.fallback_font
	for p in _popups:
		var k: float = p.t
		var size := 22 if p.big else 16
		var pos: Vector2 = p.at + Vector2(-10, -26.0 * k)
		var col := Palette.COIN if p.big else Palette.WHITE
		col.a = 1.0 - maxf(0.0, k - 0.6) / 0.4
		var out := Palette.OUTLINE
		out.a = col.a
		draw_string_outline(font, pos, p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, out)
		draw_string(font, pos, p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
