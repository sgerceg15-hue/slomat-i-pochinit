## Команда из двух героев (docs/GDD.md, раздел 2).
## Режим одного игрока: управляешь одним героем, Tab / Y переключает героя,
## второй идёт следом (напарник-«хвост»), F / LB — «стой здесь» / «за мной».
## Одному можно играть и WASD, и стрелками. Кооператив включается кнопкой
## F2 / Back или любой кнопкой второго геймпада; F2 / Back выключает его.
## В кооперативе героев связывает «корпоративная резинка»: дальше
## max_separation_x разойтись нельзя, убегающего мягко тянет назад.
class_name Party
extends Node

signal mode_changed(coop: bool)
signal active_changed(hero: Player)
signal companion_teleported(hero: Player)
signal band_stretched(hero: Player)
signal stay_changed(staying: bool)
## Этап 9: герой упал за край уровня (Morale снимает за это мораль).
signal fell_out(hero: Player)

enum Mode { SINGLE, COOP }

## Наибольшее расстояние между героями по горизонтали в кооперативе
## (подобрано так, чтобы оба помещались в кадр при самом дальнем отдалении камеры).
@export var max_separation_x := 22.0 * Palette.TILE
## За сколько пикселей до предела резинка начинает тормозить убегающего.
@export var band_soft_zone := 40.0
## Разошлись по вертикали дальше этого дольше vertical_grace секунд —
## нижнего героя переносит к верхнему (например, один упал в яму).
@export var max_separation_y := 11.0 * Palette.TILE
@export var vertical_grace := 2.5

var heroes: Array[Player] = []
var mode := Mode.SINGLE
var active_index := 0
var staying := false
var brain := CompanionBrain.new()
var level: LevelLoader
## Этап 8б: куда вернуть упавшего за край героя (индекс героя → точка);
## Main отдаёт сюда последний флажок-чекпоинт. Пусто — старт героя.
var respawn_fn: Callable
## Этап 8б: проверка «герой застрял и ждёт спасения» (Rescue.is_trapped).
## Пока активный герой застрял, напарник к нему не телепортируется.
var trapped_fn: Callable

var _pad2_pressed := false  # нажата кнопка второго геймпада (он подключает игрока 2)
var _prev := {}            # действие → было ли зажато в прошлом кадре
var _vertical_time := 0.0
var _boing_cooldown := 0.0
var _sfx := {}

func _ready() -> void:
	# Резинку и след считаем после того, как герои сдвинулись в этом кадре.
	process_physics_priority = 10
	brain.teleport_requested.connect(_on_teleport_requested)
	for n in ["boing", "poof", "click"]:
		var p := AudioStreamPlayer.new()
		p.stream = {"boing": Synth.boing(), "poof": Synth.poof(), "click": Synth.click()}[n]
		p.volume_db = -6.0
		p.bus = &"Sfx"
		add_child(p)
		_sfx[n] = p

## heroes[0] — Бахлан (игрок 1 в кооперативе), heroes[1] — Гвоздев (игрок 2).
func setup(hero_list: Array[Player], lvl: LevelLoader) -> void:
	heroes = hero_list
	level = lvl
	for h in heroes:
		if not h.has_node("Badge"):
			var b := HeroBadge.new()
			b.name = "Badge"
			h.add_child(b)
	_apply_mode()

func active_hero() -> Player:
	return heroes[active_index]

func companion() -> Player:
	return heroes[1 - active_index]

func is_coop() -> bool:
	return mode == Mode.COOP

# --- Переключения ----------------------------------------------------------

func switch_hero() -> void:
	if is_coop():
		return
	active_index = 1 - active_index
	_play("click")
	_apply_mode()
	active_changed.emit(active_hero())

func toggle_stay() -> void:
	if is_coop():
		return
	staying = not staying
	brain.staying = staying
	if not staying:
		# «За мной!»: если напарник далеко, его след мог потеряться — начнём заново.
		if brain.cursor >= brain.trail.size():
			brain.reset_trail()
	_play("click")
	_update_badges()
	stay_changed.emit(staying)

func set_coop(on: bool) -> void:
	var m := Mode.COOP if on else Mode.SINGLE
	if m == mode:
		return
	mode = m
	_vertical_time = 0.0
	_apply_mode()
	mode_changed.emit(on)

func _apply_mode() -> void:
	if heroes.size() < 2:
		return
	if is_coop():
		# Кто играл, остаётся у игрока 1; второй герой достаётся игроку 2.
		active_hero().input_prefix = "p1"
		companion().input_prefix = "p2"
		for h in heroes:
			h.alt_prefix = ""
			h.control = Player.Ctrl.PLAYER
			h.brain = null
	else:
		var a := active_hero()
		var c := companion()
		a.input_prefix = "p1"
		a.alt_prefix = "p2"
		a.control = Player.Ctrl.PLAYER
		c.alt_prefix = ""
		a.brain = null
		c.control = Player.Ctrl.COMPANION
		c.brain = brain
		brain.staying = staying
		brain.set_leader(a)
	_update_badges()

func _update_badges() -> void:
	for h in heroes:
		var b: HeroBadge = h.get_node("Badge")
		if is_coop():
			b.set_player(Palette.PLAYER1_MARK if h.input_prefix == "p1" else Palette.PLAYER2_MARK)
			b.set_staying(false)
		else:
			var is_active := h == active_hero()
			b.set_player(Palette.PLAYER1_MARK if is_active else Color.TRANSPARENT)
			b.set_staying(staying and not is_active)

# --- Кадр ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if heroes.size() < 2:
		return
	_boing_cooldown = maxf(_boing_cooldown - delta, 0.0)
	if _pressed("coop_toggle"):
		set_coop(not is_coop())
	elif not is_coop() and _pad2_pressed:
		set_coop(true)
	_pad2_pressed = false
	if _pressed("switch_hero"):
		switch_hero()
	if _pressed("companion_toggle"):
		toggle_stay()

	if is_coop():
		_rubber_band()
		_vertical_check(delta)
	else:
		brain.record()
	_fall_check()

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.device == 1:
		_pad2_pressed = true

## «Только что нажато» считаем сами, как в Player: так нажатие не теряется.
func _pressed(action: String) -> bool:
	var held := Input.is_action_pressed(action)
	var was: bool = _prev.get(action, false)
	_prev[action] = held
	return held and not was

# --- Резинка (кооператив) ---------------------------------------------------

func _rubber_band() -> void:
	var a := heroes[0]
	var b := heroes[1]
	if a.fired or b.fired:
		return
	var dx := b.global_position.x - a.global_position.x
	var dist := absf(dx)
	var soft_start := max_separation_x - band_soft_zone
	if dist <= soft_start:
		return
	# Направление «от напарника» для каждого героя.
	var out_a := -signf(dx)
	var out_b := signf(dx)
	var a_out := signf(a.velocity.x) == out_a
	var b_out := signf(b.velocity.x) == out_b
	# В мягкой зоне притормаживаем того, кто убегает.
	var k := clampf((dist - soft_start) / band_soft_zone, 0.0, 1.0)
	if a_out:
		a.velocity.x *= 1.0 - k * 0.5
	if b_out:
		b.velocity.x *= 1.0 - k * 0.5
	var over := dist - max_separation_x
	if over <= 0.0:
		return
	# Дальше предела: тянем назад того, кто убегал (если оба или никто — обоих поровну).
	var pulled: Array[Player] = []
	if a_out and not b_out:
		pulled = [a]
	elif b_out and not a_out:
		pulled = [b]
	else:
		pulled = [a, b]
	for h in pulled:
		var out := out_a if h == a else out_b
		h.move_and_collide(Vector2(-out * over / pulled.size(), 0.0))
		if signf(h.velocity.x) == out:
			h.velocity.x = 0.0
		if _boing_cooldown <= 0.0:
			_boing_cooldown = 0.6
			_play("boing")
			h.get_node("Badge").exclaim()
		band_stretched.emit(h)

## Насколько натянута резинка: 0 — свободно, 1 — на пределе.
func band_tension() -> float:
	if not is_coop() or heroes.size() < 2:
		return 0.0
	var dist := absf(heroes[1].global_position.x - heroes[0].global_position.x)
	return clampf((dist - (max_separation_x - band_soft_zone * 3.0)) / (band_soft_zone * 3.0), 0.0, 1.0)

func _vertical_check(delta: float) -> void:
	var a := heroes[0]
	var b := heroes[1]
	if a.fired or b.fired or absf(a.global_position.y - b.global_position.y) <= max_separation_y:
		_vertical_time = 0.0
		return
	_vertical_time += delta
	if _vertical_time < vertical_grace:
		return
	_vertical_time = 0.0
	var lower := a if a.global_position.y > b.global_position.y else b
	var upper := b if lower == a else a
	if upper.is_on_floor():
		_teleport(lower, upper.global_position)

# --- Падение за край уровня и телепорт ---------------------------------------

func _fall_check() -> void:
	if level == null:
		return
	var bottom := level.pixel_rect().end.y + Palette.TILE * 4
	for h in heroes:
		if h.global_position.y <= bottom or h.fired:
			continue
		var other := heroes[1 - heroes.find(h)]
		var to := level.get_spawn("@" if h == heroes[0] else "&")
		if respawn_fn.is_valid():
			to = respawn_fn.call(heroes.find(h))
		if other.is_on_floor() and other.global_position.y <= bottom:
			to = other.global_position
		_teleport(h, to)
		_after_jump(h)
		fell_out.emit(h)

## Героя перенесло (упал за край, «принят на работу» у флажка): след напарника
## начинается заново, чтобы «хвост» не бежал по старому пути.
func _after_jump(h: Player) -> void:
	if not is_coop():
		if h == active_hero():
			brain.reset_trail()
		else:
			brain.cursor = brain.trail.size()

## Этап 9: герой снова в строю после «увольнения» (Morale).
func hero_respawned(h: Player) -> void:
	_after_jump(h)
	_vertical_time = 0.0

func _on_teleport_requested(hero: Player, to: Vector2) -> void:
	if trapped_fn.is_valid() and trapped_fn.call(active_hero()):
		return
	if hero.fired or active_hero().fired:
		return
	_teleport(hero, to)
	companion_teleported.emit(hero)

func _teleport(hero: Player, to: Vector2) -> void:
	Poof.spawn(hero.get_parent(), hero.global_position)
	hero.teleport(to)
	Poof.spawn(hero.get_parent(), to)
	hero.get_node("Badge").exclaim()
	_play("poof")

func _play(n: String) -> void:
	if _sfx.has(n):
		_sfx[n].play()
