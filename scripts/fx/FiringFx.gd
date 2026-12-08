## Этап 9. Анимации «увольнения» (смерти) и «приёма на работу» (респавна),
## docs/GDD.md, раздел 7A. Только анимация, никакого текста.
##
## Варианты (реестр data/firing.json):
##   cactus_box     — герой съёживается в коробку, сверху вырастает кактус,
##                    приезжает крот с тележкой и грустно увозит коробку;
##   stamp          — с потолка падает печать-штамп с крестом и вдавливает героя в пол;
##   paper_plane    — герой складывается в бумажный самолётик и улетает;
##   blueprint_roll — на героя падает чертёж, сворачивается в рулон и укатывается.
##   folder (приём) — из папки «личное дело» с пружинным «боинг» выскакивает герой,
##                    сверху падает его каска («дзинь»).
## Если у варианта в реестре указана папка с принятым артом (art), играются кадры
## frame_000.png..., иначе рисует заглушка ниже. Заглушка работает и с артом героя:
## она двигает, сплющивает и прячет узел Visual героя.
class_name FiringFx
extends Node2D

var hero: Player
var id := ""
var length := 1.6
var rehire := false
var t := 0.0
var f := 1.0
var body_col := Palette.DEMOLISHER_BODY
var helmet_col := Palette.DEMOLISHER_HELMET
var _sfx: SfxBank
var _played := {}
var _art: AnimatedSprite2D

static func spawn(h: Player, info: Dictionary, is_rehire: bool, sfx: SfxBank = null) -> FiringFx:
	var fx := FiringFx.new()
	fx.hero = h
	fx.id = String(info.get("id", "stamp"))
	fx.length = float(info.get("time", 1.6))
	fx.rehire = is_rehire
	fx._sfx = sfx
	fx.z_index = 7
	if h.visual != null:
		fx.f = float(h.visual.facing)
		if "placeholder_body" in h.visual:
			fx.body_col = h.visual.placeholder_body
			fx.helmet_col = h.visual.placeholder_helmet
	h.get_parent().add_child(fx)
	fx.global_position = h.global_position
	fx._try_art(String(info.get("art", "")), float(info.get("fps", 12.5)))
	return fx

## Принятый арт: папка с кадрами frame_000.png, frame_001.png... (ноги — низ по центру).
func _try_art(folder: String, fps: float) -> void:
	if folder == "":
		return
	if not folder.ends_with("/"):
		folder += "/"
	var frames := SpriteFrames.new()
	var i := 0
	while ResourceLoader.exists("%sframe_%03d.png" % [folder, i]):
		frames.add_frame("default", load("%sframe_%03d.png" % [folder, i]))
		i += 1
	if i == 0:
		return
	frames.set_animation_loop("default", false)
	frames.set_animation_speed("default", fps)
	_art = AnimatedSprite2D.new()
	_art.sprite_frames = frames
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art.centered = false
	var sz: Vector2 = frames.get_frame_texture("default", 0).get_size()
	_art.offset = Vector2(-sz.x / 2.0, -sz.y)
	_art.scale.x = f
	add_child(_art)
	_art.play("default")
	length = maxf(length, i / fps)

func _process(delta: float) -> void:
	t += delta
	if not is_instance_valid(hero):
		queue_free()
		return
	if _art != null:
		hero.visual.visible = rehire and t >= length
	elif rehire:
		_rehire_step()
	else:
		match id:
			"cactus_box": _box_step()
			"stamp": _stamp_step()
			"paper_plane": _plane_step()
			"blueprint_roll": _roll_step()
			_: _stamp_step()
	if t >= length:
		if rehire:
			_reset_visual()
		elif hero.fired:
			hero.visual.visible = false
		queue_free()
		return
	queue_redraw()

func _reset_visual() -> void:
	var v := hero.visual
	v.visible = true
	v.position = Vector2.ZERO
	v.rotation = 0.0
	v.scale = Vector2.ONE

func _once(key: String, at: float, sound: String, pitch: float = 1.0) -> void:
	if t >= at and not _played.has(key):
		_played[key] = true
		if _sfx != null:
			_sfx.play(sound, pitch)

static func _k(t0: float, a: float, b: float) -> float:
	return clampf((t0 - a) / (b - a), 0.0, 1.0)

static func _ease_out(k: float) -> float:
	return 1.0 - (1.0 - k) * (1.0 - k)

# --- Шаги: что делать с героем ---------------------------------------------------

func _box_step() -> void:
	var v := hero.visual
	var k := _k(t, 0.0, 0.35)
	v.scale = Vector2.ONE * (1.0 - 0.7 * k)
	v.position = Vector2(0, 14.0 * k)
	v.visible = t < 0.35
	_once("pop", 0.35, "pop", 0.9)
	_once("cart", 0.55, "creak", 1.4)
	_once("sad", 1.05, "squeak", 0.7)

func _stamp_step() -> void:
	var v := hero.visual
	_once("whistle", 0.0, "slide", 0.8)
	if t >= 0.3:
		_once("thud", 0.3, "thud", 0.8)
		v.scale = Vector2(1.7, 0.1)
		v.modulate.a = 1.0 - _k(t, 0.9, 1.5)

func _plane_step() -> void:
	var v := hero.visual
	var k := _k(t, 0.0, 0.4)
	v.scale = Vector2(cos(k * PI * 3.0) * (1.0 - 0.5 * k), 1.0 - 0.5 * k)
	v.visible = t < 0.4
	_once("fold", 0.0, "slide", 1.3)
	_once("fly", 0.45, "whoosh", 1.2)

func _roll_step() -> void:
	var v := hero.visual
	v.visible = t < 0.3
	_once("sheet", 0.05, "whoosh", 0.7)
	_once("roll", 0.35, "slide", 1.0)
	_once("away", 0.85, "creak", 0.8)

func _rehire_step() -> void:
	var v := hero.visual
	_once("open", 0.12, "pop", 1.2)
	_once("boing", 0.2, "boing", 1.0)
	_once("ding", 0.55, "ding", 1.3)
	var k := _k(t, 0.2, 0.55)
	v.visible = t >= 0.2
	# Пружина: 0,2 → 1,25 → 1,0.
	var s := 0.2 + 1.05 * _ease_out(minf(k * 1.6, 1.0)) - 0.25 * maxf(k * 1.6 - 1.0, 0.0) / 0.6
	v.scale = Vector2(1.0, 1.0) * clampf(s, 0.2, 1.25)
	v.position = Vector2.ZERO

# --- Рисунок ------------------------------------------------------------------

func _draw() -> void:
	if _art != null:
		return
	if rehire:
		_draw_rehire()
		return
	match id:
		"cactus_box": _draw_box()
		"stamp": _draw_stamp()
		"paper_plane": _draw_plane()
		"blueprint_roll": _draw_roll()
		_: _draw_stamp()

func _outlined_rect(r: Rect2, c: Color) -> void:
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, c)

func _draw_box() -> void:
	# Тележка с кротом: въезжает сзади, ждёт, увозит коробку вперёд.
	var cart_x := -f * 150.0
	if t >= 0.55:
		cart_x = lerpf(-f * 150.0, -f * 34.0, _ease_out(_k(t, 0.55, 0.9)))
	if t >= 1.05:
		cart_x = lerpf(0.0, f * 280.0, pow(_k(t, 1.05, 1.9), 1.6))
	elif t >= 0.9:
		cart_x = lerpf(-f * 34.0, 0.0, _k(t, 0.9, 1.05))
	# Коробка: растёт вокруг героя, потом прыгает на тележку.
	var bh := 22.0 * _k(t, 0.0, 0.3)
	var box_pos := Vector2.ZERO
	if t >= 0.9:
		var hop := _k(t, 0.9, 1.05)
		box_pos = Vector2(lerpf(0.0, cart_x, hop), -10.0 * hop - sin(hop * PI) * 18.0)
		if t >= 1.05:
			box_pos = Vector2(cart_x, -10.0)
	if t >= 0.5:
		_draw_cart(Vector2(cart_x, 0))
	if bh > 0.5:
		var r := Rect2(box_pos + Vector2(-14, -bh), Vector2(28, bh))
		_outlined_rect(r, Palette.CARDBOARD)
		draw_line(r.position + Vector2(0, 5), r.position + Vector2(28, 5), Palette.CARDBOARD_DARK, 1.0)
		# Клапаны коробки закрываются.
		var flap := 1.0 - _k(t, 0.35, 0.5)
		if t >= 0.35 and flap > 0.0:
			draw_line(r.position, r.position + Vector2(-8 * flap, -8 * flap), Palette.CARDBOARD_DARK, 3.0)
			draw_line(r.position + Vector2(28, 0), r.position + Vector2(28 + 8 * flap, -8 * flap), Palette.CARDBOARD_DARK, 3.0)
		# Кактус в горшке вырастает сверху.
		if t >= 0.45:
			var c := minf(_k(t, 0.45, 0.6) * 1.3, 1.0 + 0.3 * sin(_k(t, 0.45, 0.7) * PI))
			var top := box_pos + Vector2(0, -bh)
			draw_rect(Rect2(top + Vector2(-5, -6 * c), Vector2(10, 6 * c)), Palette.POT)
			draw_rect(Rect2(top + Vector2(-2.5, -18 * c), Vector2(5, 12 * c)), Palette.CACTUS)
			draw_rect(Rect2(top + Vector2(2.5, -14 * c), Vector2(4, 2.5 * c)), Palette.CACTUS)
			draw_rect(Rect2(top + Vector2(5, -18 * c), Vector2(2.5, 5 * c)), Palette.CACTUS)

func _draw_cart(at: Vector2) -> void:
	var r := Rect2(at + Vector2(-18, -10), Vector2(36, 7))
	_outlined_rect(r, Palette.STONE)
	draw_circle(at + Vector2(-11, -2), 3.5, Palette.OUTLINE)
	draw_circle(at + Vector2(11, -2), 3.5, Palette.OUTLINE)
	# Крот толкает тележку сзади (по ходу движения — за ней).
	var m := at + Vector2(-f * 27, -9)
	draw_circle(m, 8.0, Palette.OUTLINE)
	draw_circle(m, 7.0, Palette.MOLE)
	draw_circle(m + Vector2(f * 6, -1), 2.0, Color("e8a0a0"))  # нос
	draw_rect(Rect2(m + Vector2(f * 2 - 1, -4), Vector2(2, 2)), Palette.OUTLINE)  # глаз
	draw_line(m + Vector2(0, 3), m + Vector2(f * 1, 9), Palette.STAMP_RED, 2.0)  # галстук
	draw_rect(Rect2(m + Vector2(-6, -10), Vector2(12, 3)), Palette.BUILDER_HELMET)  # каска

func _draw_stamp() -> void:
	var y := -240.0
	if t < 0.3:
		var k := _k(t, 0.0, 0.3)
		y = lerpf(-240.0, 0.0, k * k)
	elif t < 0.55:
		y = 0.0
	else:
		y = lerpf(0.0, -260.0, _ease_out(_k(t, 0.55, 0.95)))
	# Отпечаток на полу после удара.
	if t >= 0.3:
		var a := 1.0 - _k(t, 1.2, 1.6)
		var c := Color(Palette.STAMP_RED, 0.85 * a)
		draw_line(Vector2(-14, -1), Vector2(14, -1), c, 3.0)
		draw_line(Vector2(-8, -6), Vector2(8, 4), c, 3.0)
		draw_line(Vector2(-8, 4), Vector2(8, -6), c, 3.0)
	if y > -250.0:
		var base := Rect2(Vector2(-24, y - 14), Vector2(48, 14))
		_outlined_rect(base, Palette.STAMP_RED)
		_outlined_rect(Rect2(Vector2(-5, y - 40), Vector2(10, 26)), Palette.STAMP_HANDLE)
		draw_circle(Vector2(0, y - 44), 9.0, Palette.OUTLINE)
		draw_circle(Vector2(0, y - 44), 8.0, Palette.STAMP_HANDLE)
		# Крест на «лице» печати.
		draw_line(Vector2(-6, y - 11), Vector2(6, y - 3), Palette.WHITE, 2.0)
		draw_line(Vector2(-6, y - 3), Vector2(6, y - 11), Palette.WHITE, 2.0)

func _draw_plane() -> void:
	if t < 0.4:
		return
	var k := _k(t, 0.4, length)
	var p := Vector2(f * 320.0 * k, -32.0 - 170.0 * k * k + sin(k * 9.0) * 12.0)
	var k2 := minf(k + 0.02, 1.0)
	var p2 := Vector2(f * 320.0 * k2, -32.0 - 170.0 * k2 * k2 + sin(k2 * 9.0) * 12.0)
	var dir := (p2 - p).normalized() if p2 != p else Vector2(f, 0)
	var n := Vector2(-dir.y, dir.x)
	var pop := minf(_k(t, 0.4, 0.5) * 1.0, 1.0)
	var nose := p + dir * 16.0 * pop
	var tail_up := p - dir * 12.0 * pop - n * 9.0 * pop
	var tail_dn := p - dir * 12.0 * pop + n * 9.0 * pop
	var pts := PackedVector2Array([nose, tail_up, p - dir * 6.0 * pop, tail_dn])
	draw_colored_polygon(pts, Palette.PAPER)
	pts.append(nose)
	draw_polyline(pts, Palette.OUTLINE, 1.0)
	draw_line(nose, p - dir * 6.0 * pop, Palette.STONE, 1.0)
	# Полоска цвета каски — чтобы было видно, кто улетел.
	draw_line(p - dir * 9.0 * pop - n * 4.0 * pop, p - dir * 9.0 * pop + n * 4.0 * pop, helmet_col, 2.0)

func _draw_roll() -> void:
	var w := 34.0
	if t < 0.3:
		var y := lerpf(-130.0, -62.0, _k(t, 0.0, 0.3))
		_draw_sheet(Rect2(Vector2(-w / 2.0, y), Vector2(w, 62)))
		return
	if t < 0.7:
		# Лист сворачивается снизу вверх... и падает рулоном.
		var k := _k(t, 0.3, 0.7)
		var h := lerpf(62.0, 12.0, k)
		_draw_sheet(Rect2(Vector2(-w / 2.0, -h), Vector2(w, h)))
		draw_circle(Vector2(0, -h + 2), 6.0 + 2.0 * k, Palette.OUTLINE)
		return
	var x := 0.0
	if t >= 0.85:
		x = f * 280.0 * pow(_k(t, 0.85, length), 1.4)
	var c := Vector2(x, -7)
	var r := Rect2(c + Vector2(-w / 2.0, -7), Vector2(w, 14))
	_outlined_rect(r, Palette.BLUEPRINT)
	# Полоски вращаются — рулон катится.
	var ang := x / 7.0
	for i in 3:
		var yy := sin(ang + i * TAU / 3.0) * 6.0
		draw_line(c + Vector2(-w / 2.0, yy), c + Vector2(w / 2.0, yy), Palette.BUILDER_BODY, 1.0)
	draw_circle(c + Vector2(w / 2.0, 0), 6.0, Palette.OUTLINE)
	draw_circle(c + Vector2(w / 2.0, 0), 5.0, Palette.BLUEPRINT)
	draw_arc(c + Vector2(w / 2.0, 0), 3.0, ang, ang + 4.5, 8, Palette.BUILDER_BODY, 1.0)

func _draw_sheet(r: Rect2) -> void:
	_outlined_rect(r, Palette.BLUEPRINT)
	var x := r.position.x + 6.0
	while x < r.end.x:
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(Palette.BUILDER_BODY, 0.5), 1.0)
		x += 8.0
	var y := r.position.y + 6.0
	while y < r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(Palette.BUILDER_BODY, 0.5), 1.0)
		y += 8.0

func _draw_rehire() -> void:
	var pop := minf(_k(t, 0.0, 0.12) * 1.2, 1.0)
	var fade := 1.0 - _k(t, 0.55, 0.7)
	if pop <= 0.0 or fade <= 0.0:
		return
	var c := Color(1, 1, 1, fade)
	var r := Rect2(Vector2(-17, -16) * pop, Vector2(34, 16) * pop)
	draw_rect(r.grow(1), Palette.OUTLINE * c)
	draw_rect(r, Palette.FOLDER * c)
	draw_rect(Rect2(r.position + Vector2(3, 6) * pop, Vector2(28, 2) * pop), Palette.FOLDER_DARK * c)
	# Крышка-клапан папки откидывается назад.
	var open := _k(t, 0.12, 0.22)
	var hinge := Vector2(-f * 17.0 * pop, -16.0 * pop)
	var lid_end := hinge + Vector2(f * 34.0 * pop, 0).rotated(-f * open * 2.2)
	draw_line(hinge, lid_end, Palette.OUTLINE * c, 5.0)
	draw_line(hinge, lid_end, Palette.FOLDER_DARK * c, 3.0)
	# Каска падает сверху прямо на голову.
	if t >= 0.3 and t < 0.56:
		var hy := lerpf(-130.0, -60.0, pow(_k(t, 0.3, 0.55), 2.0))
		var hr := Rect2(Vector2(-13, hy), Vector2(26, 9))
		draw_rect(hr.grow(1), Palette.OUTLINE)
		draw_rect(hr, helmet_col)
