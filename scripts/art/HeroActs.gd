## Этап 6в. «Живость» героя без слов (docs/GDD.md, раздел 7J1):
##   - значки-эмоции над головой (!, ?, ..., звёздочки, нотки, капля пота...);
##   - короткие позы-реакции (вздрогнул, закрыл глаза, хлопает, оглянулся...);
##   - idle-сценки, когда герой стоит без дела 3 секунды (бутерброд, чертёж...);
##   - лишние каски на голове (подобрал каску — надел поверх своей).
## Всё рисуется кодом поверх героя (заглушки до арта этапа 9 и далее).
## Позы только двигают узел Visual (смещение, наклон, масштаб) и дорисовывают
## руки и предметы: управление героем они не трогают и движение не мешают.
## Какие позы и сценки когда играть, решает GagSystem по data/gags.json.
class_name HeroActs
extends Node2D

## Началась поза или сценка (idle — сценка безделья). Для GagSystem: «что-то смешное случилось».
signal act_started(act: String, idle: bool)

## Высота лица и рук над ногами (пиксели): по ним рисуются руки и предметы.
const FACE_Y := -44.0
const HAND_Y := -30.0
const HEAD_TOP := -60.0

## Позы-реакции и их длительность (сек).
const POSES := {
	"flinch": 0.45, "cover_eyes": 1.3, "cover_head": 1.1, "applaud": 1.4,
	"look_back": 1.3, "dizzy": 1.2, "shiver": 0.9, "sneeze": 0.8, "tug": 0.9,
	"proud": 1.1, "hide": 1.4, "laugh": 1.1, "look_up": 1.0,
}
## Idle-сценки и их длительность (сек). Набор каждого героя — в data/gags.json, раздел "idle".
const IDLES := {
	"juggle": 3.2, "sandwich": 3.0, "whistle": 2.4, "yawn": 2.0, "flex": 2.0,
	"blueprint": 3.2, "helmet_slip": 2.4, "measure": 2.6, "doodle": 3.0,
	# Этап 14: ещё по пять сценок на героя (GDD 7J1, цель — 10 на героя).
	# Бахлан: ковыряет в носу ручкой кирки, чешет затылок каской, чиркает спичкой
	# и обжигает пальцы, засыпает стоя, любуется своей шашкой.
	"nose_pick": 2.6, "scratch": 2.4, "match_burn": 2.8, "nap": 3.2, "admire": 2.6,
	# Гвоздев: ватерпас (пузырёк убегает, он клонится следом), пересчёт досок на
	# пальцах (сбился), термос (обжёгся), полирует каску (блик слепит), гвоздь
	# в воздух — молотком по пальцу.
	"level_tool": 3.0, "count_planks": 3.0, "tea": 3.0, "polish": 2.6, "hammer_thumb": 2.6,
}
const EMOTES := ["!", "?", "...", "skull", "stars", "heart", "notes", "sweat", "zzz", "coin", "anger"]

var hero: Player
## Idle-сценки этого героя (из data/gags.json).
var idle_list: Array = []
## Через сколько секунд безделья начинается первая сценка и пауза между сценками.
var idle_after := 3.0
var idle_gap := Vector2(3.5, 5.5)

var pose := ""
var pose_t := 0.0
var pose_len := 0.0
## Откуда пришло событие (-1 слева, 1 справа): для «оглянуться» и «спрятаться».
var pose_dir := 0
var is_idle_act := false
var emote := ""
var emote_t := 0.0
var emote_len := 0.0
## Каски поверх своей (подобрал каску — надел сверху). Слетают от удара.
var extra_helmets := 0

var _still := 0.0
var _next_idle := 0.0
var _last_idle := ""
var _marks := {}           # какие «моменты» сценки уже сработали
var _drops: Array = []     # упавшие предметы: {kind, p (мир), v, rot, t}
var _time := 0.0
var _touched_visual := false
var _sfx: SfxBank

func _ready() -> void:
	z_index = 6
	_sfx = SfxBank.new().setup(["clap", "whistle", "pop", "ding", "sneeze", "squeak", "slide", "fizz", "boing", "knock"], -12.0)
	add_child(_sfx)

func setup(h: Player, idles: Array, after: float, gap: Vector2) -> void:
	hero = h
	idle_list = idles
	idle_after = after
	idle_gap = gap

## Поза-реакция. Возвращает false, если такой позы нет или герой уже реагирует
## на что-то другое (force — продолжение того же гэга или механика вроде удара).
func play_pose(p: String, dir: int = 0, force: bool = false) -> bool:
	if not POSES.has(p) or (busy() and not force) or (hero != null and hero.fired):
		return false
	_start(p, POSES[p], false)
	pose_dir = dir
	if p == "applaud":
		_sfx.play("clap")
	return true

## Idle-сценка (без проверки «стоит ли без дела»).
func play_idle(act: String) -> bool:
	if not IDLES.has(act) or (hero != null and hero.fired):
		return false
	_start(act, IDLES[act], true)
	_last_idle = act
	if act == "whistle":
		_sfx.play("whistle")
	return true

func _start(p: String, length: float, idle: bool) -> void:
	_reset_visual()
	pose = p
	pose_t = 0.0
	pose_len = length
	is_idle_act = idle
	_marks.clear()
	act_started.emit(p, idle)

## Идёт поза-реакция (idle-сценку реакция может перебить).
func busy() -> bool:
	return pose != "" and not is_idle_act

func stop() -> void:
	pose = ""
	is_idle_act = false
	_reset_visual()

func show_emote(kind: String, seconds: float = 1.2) -> void:
	emote = kind
	emote_t = 0.0
	emote_len = seconds

var _lost_at := -10.0

## Этап 9: каска слетела только что (этим же ударом).
func helmet_just_lost() -> bool:
	return _time - _lost_at < 0.3

func add_helmet() -> void:
	extra_helmets = mini(extra_helmets + 1, 4)
	_sfx.play("ding", 1.2)

## Верхняя каска слетает (удар, взрыв). Возвращает true, если было что терять.
## Этап 9: за один удар слетает одна каска — и гэг, и мораль спрашивают об этом,
## поэтому вторая потеря в течение 0,3 с не считается.
func lose_helmet() -> bool:
	if extra_helmets <= 0 or helmet_just_lost():
		return false
	extra_helmets -= 1
	_lost_at = _time
	_drops.append({"kind": "helmet", "p": global_position + Vector2(0, HEAD_TOP - 6 - 7 * extra_helmets),
		"v": Vector2(randf_range(-90, 90), -220), "rot": 0.0, "t": 0.0})
	_sfx.play("ding", 0.9)
	return true

## Герой стоит без дела: на земле, не двигается, ничего не делает.
func is_still() -> bool:
	if hero == null:
		return false
	return hero.is_on_floor() and absf(hero.velocity.x) < 5.0 and hero._action_time <= 0.0 \
		and not hero.climbing and not hero.frozen

func _process(delta: float) -> void:
	_time += delta
	if hero == null:
		return
	_tick_idle(delta)
	if pose != "":
		pose_t += delta
		_moments()
		if pose_t >= pose_len:
			stop()
		else:
			_apply_pose()
	if emote != "":
		emote_t += delta
		if emote_t >= emote_len:
			emote = ""
	_tick_drops(delta)
	queue_redraw()

func _tick_idle(delta: float) -> void:
	if not is_still():
		_still = 0.0
		_next_idle = 0.0
		if is_idle_act:
			stop()   # пошёл — сценка обрывается сразу
		return
	_still += delta
	if pose != "" or _still < idle_after or idle_list.is_empty():
		return
	_next_idle -= delta
	if _next_idle > 0.0:
		return
	var options := idle_list.filter(func(a): return a != _last_idle)
	if options.is_empty():
		options = idle_list
	var act: String = options[randi() % options.size()]
	play_idle(act)
	_next_idle = IDLES.get(act, 2.0) + randf_range(idle_gap.x, idle_gap.y)

# Одноразовые «моменты» внутри сценок: эмоция, звук, падающий предмет.
func _moments() -> void:
	var k := pose_t / pose_len
	match pose:
		"juggle":
			_at(0.78, func(): show_emote("sweat", 1.0))
		"sandwich":
			_at(0.55, func():
				_drops.append({"kind": "sandwich", "p": global_position + Vector2(_face() * 12, FACE_Y + 8),
					"v": Vector2(_face() * 70, -60), "rot": 0.0, "t": 0.0})
				_sfx.play("slide"))
			_at(0.7, func(): show_emote("...", 1.0))
		"yawn":
			_at(0.1, func(): show_emote("zzz", 1.6))
		"blueprint":
			_at(0.45, func(): show_emote("?", 0.9))
			_at(0.8, func():
				_drops.append({"kind": "blueprint", "p": global_position + Vector2(_face() * 10, -40),
					"v": Vector2(_face() * 30, -30), "rot": 0.0, "t": 0.0}))
		"measure":
			_at(0.62, func():
				_sfx.play("pop", 0.7)
				show_emote("stars", 0.9))
		"doodle":
			_at(0.85, func(): show_emote("heart", 1.0))
		"flex":
			_at(0.2, func(): show_emote("notes", 1.2))
		"nose_pick":
			_at(0.7, func(): show_emote("sweat", 0.8))
			_at(0.85, func(): _sfx.play("sneeze", 1.5))
		"scratch":
			_at(0.35, func(): show_emote("?", 1.2))
		"match_burn":
			_at(0.3, func(): _sfx.play("fizz", 1.6))
			_at(0.55, func():
				show_emote("anger", 0.9)
				_sfx.play("squeak", 1.4))
		"nap":
			_at(0.1, func(): show_emote("zzz", 1.8))
			_at(0.72, func():
				show_emote("!", 0.8)
				_sfx.play("boing", 1.4))
		"admire":
			_at(0.25, func(): show_emote("heart", 1.4))
		"level_tool":
			_at(0.55, func(): show_emote("?", 0.9))
		"count_planks":
			_at(0.3, func(): _sfx.play("pop", 1.3))
			_at(0.45, func(): _sfx.play("pop", 1.4))
			_at(0.6, func(): _sfx.play("pop", 1.5))
			_at(0.75, func(): show_emote("?", 1.0))
		"tea":
			_at(0.55, func():
				show_emote("sweat", 0.9)
				_sfx.play("squeak", 1.6))
		"polish":
			_at(0.6, func():
				show_emote("stars", 0.8)
				_sfx.play("ding", 1.8))
		"hammer_thumb":
			_at(0.3, func(): _sfx.play("knock", 1.4))
			_at(0.5, func(): _sfx.play("knock", 1.4))
			_at(0.7, func():
				_sfx.play("knock", 0.9)
				show_emote("anger", 1.0))
		"applaud":
			for i in 6:
				_at(0.12 + i * 0.13, func(): _sfx.play("clap", randf_range(0.9, 1.2)))
		"sneeze":
			_at(0.5, func(): _sfx.play("sneeze", 1.3))
	if k >= 1.0:
		return

func _at(k: float, fn: Callable) -> void:
	if pose_t / pose_len >= k and not _marks.has(k):
		_marks[k] = true
		fn.call()

func _face() -> int:
	return hero.facing if hero != null else 1

# --- Позы: двигаем Visual ----------------------------------------------------

func _apply_pose() -> void:
	var v: Node2D = hero.visual
	if v == null:
		return
	var k := clampf(pose_t / pose_len, 0.0, 1.0)
	var f := float(_face())
	var t := pose_t
	var off := Vector2.ZERO
	var rot := 0.0
	var scl := Vector2.ONE
	var flip := 1.0
	match pose:
		"flinch":
			off.y = -sin(k * PI) * 10.0
			scl = Vector2(1.0 - 0.15 * sin(k * PI), 1.0 + 0.15 * sin(k * PI))
		"cover_eyes":
			off.x = sin(t * 60.0) * 0.8
		"cover_head", "hide":
			var c := minf(k * 6.0, 1.0) * (1.0 - maxf(k - 0.85, 0.0) / 0.15)
			var deep := 0.28 if pose == "hide" else 0.12
			scl = Vector2(1.0 + deep * 0.4 * c, 1.0 - deep * c)
			off.x = sin(t * 55.0) * 1.0 * c
		"applaud", "laugh":
			off.y = -absf(sin(t * (9.0 if pose == "applaud" else 16.0))) * (4.0 if pose == "applaud" else 3.0)
			if pose == "laugh":
				rot = sin(t * 16.0) * 0.05
		"look_back":
			flip = -1.0 if k < 0.85 else 1.0
			rot = 0.06 * sin(t * 5.0)
		"dizzy":
			rot = sin(t * 10.0) * 0.13
		"shiver":
			off.x = sin(t * 70.0) * 1.5
		"sneeze":
			if k < 0.5:
				rot = -f * 0.18 * (k / 0.5)
				scl.y = 1.0 + 0.08 * (k / 0.5)
			else:
				rot = f * 0.22 * (1.0 - (k - 0.5) / 0.5)
		"tug":
			rot = -f * 0.2 * absf(sin(t * 12.0))
		"proud", "flex":
			var c := sin(minf(k * 2.0, 1.0) * PI * 0.5) * (1.0 - maxf(k - 0.8, 0.0) / 0.2)
			scl = Vector2(1.0 + 0.14 * c, 1.0 + 0.06 * c)
			rot = -f * 0.06 * c
		"look_up":
			rot = -f * 0.12 * sin(k * PI)
		"juggle":
			off.y = -absf(sin(t * 6.0)) * 1.0
		"sandwich":
			if k > 0.3 and k < 0.5:
				off.y = -absf(sin(t * 20.0)) * 1.5
			elif k >= 0.6:
				rot = f * 0.14 * minf((k - 0.6) * 5.0, 1.0)   # грустно смотрит вниз
		"whistle":
			rot = sin(t * 4.0) * 0.07
		"yawn":
			var c := sin(clampf(k / 0.7, 0.0, 1.0) * PI)
			scl = Vector2(1.0 - 0.06 * c, 1.0 + 0.12 * c)
		"helmet_slip":
			if hero.visual.has_method("set_helmet_shift"):
				var s := 0.0
				if k < 0.15:
					s = k / 0.15
				elif k < 0.7:
					s = 1.0
				elif k < 0.85:
					s = 1.0 - (k - 0.7) / 0.15
				hero.visual.set_helmet_shift(s)
			rot = (sin(t * 3.0) * 0.05) if k < 0.7 else 0.0
		"measure":
			if k > 0.62 and k < 0.85:
				rot = -f * 0.15 * sin((k - 0.62) / 0.23 * PI)
		"doodle":
			var c := minf(k * 5.0, 1.0) * (1.0 - maxf(k - 0.8, 0.0) / 0.2)
			scl = Vector2(1.0 + 0.1 * c, 1.0 - 0.22 * c)
		"nose_pick":
			if k > 0.85:
				rot = -f * 0.2 * sin((k - 0.85) / 0.15 * PI)   # чих назад
		"scratch":
			rot = sin(t * 14.0) * 0.03
		"match_burn":
			if k > 0.55:
				off.y = -absf(sin(t * 18.0)) * 4.0 * (1.0 - k)   # подпрыгивает, трясёт рукой
		"nap":
			# Медленно клонится вперёд, клюёт носом, вздрагивает и выпрямляется.
			var lean := minf(k / 0.7, 1.0) if k < 0.72 else maxf(1.0 - (k - 0.72) * 8.0, 0.0)
			rot = f * 0.32 * lean
			off.y = 3.0 * lean
		"admire":
			rot = -f * 0.05 * sin(minf(k * 3.0, 1.0) * PI * 0.5)
		"level_tool":
			# Пузырёк уходит в сторону — Гвоздев клонится за ним всё сильнее.
			var lean := sin(clampf(k / 0.8, 0.0, 1.0) * PI * 0.5) * (1.0 - maxf(k - 0.85, 0.0) / 0.15)
			rot = f * 0.22 * lean
			off.x = f * 4.0 * lean
		"count_planks":
			off.y = -absf(sin(t * 10.0)) * 1.0
		"tea":
			if k > 0.55 and k < 0.8:
				off.x = sin(t * 60.0) * 1.2
		"polish":
			rot = sin(t * 12.0) * 0.02
		"hammer_thumb":
			if k > 0.7:
				off.y = -absf(sin(t * 20.0)) * 5.0 * (1.0 - k) / 0.3
	v.position = off
	v.rotation = rot
	v.scale = Vector2(scl.x * flip, scl.y)
	_touched_visual = true

func _reset_visual() -> void:
	if hero == null or hero.visual == null or not _touched_visual:
		return
	hero.visual.position = Vector2.ZERO
	hero.visual.rotation = 0.0
	hero.visual.scale = Vector2.ONE
	if hero.visual.has_method("set_helmet_shift"):
		hero.visual.set_helmet_shift(0.0)
	_touched_visual = false

# --- Падающие предметы (бутерброд, чертёж, каска) ------------------------------

func _tick_drops(delta: float) -> void:
	var keep: Array = []
	for d in _drops:
		d.t += delta
		if d.get("rest", false):
			if d.t < 2.5:
				keep.append(d)
			continue
		var g := 260.0 if d.kind == "blueprint" else 900.0
		d.v.y = minf(d.v.y + g * delta, 120.0 if d.kind == "blueprint" else 600.0)
		var np: Vector2 = d.p + d.v * delta
		if d.kind == "blueprint":
			np.x += sin(d.t * 7.0) * 1.2   # бумага планирует
		d.rot += delta * (3.0 if d.kind != "blueprint" else 1.0) * signf(d.v.x + 0.01)
		if hero.level != null and hero.level.is_solid(hero.level.world_to_cell(np + Vector2(0, 3))):
			d.rest = true
			d.t = 0.0
			if d.kind == "helmet":
				_sfx.play("ding", 1.5)
		else:
			d.p = np
		if d.t < 4.0:
			keep.append(d)
	_drops = keep

# --- Рисование ---------------------------------------------------------------

func _draw() -> void:
	if hero == null:
		return
	var f := float(_face())
	var vis: Node2D = hero.visual
	var off := vis.position if vis != null else Vector2.ZERO
	var sy := vis.scale.y if vis != null else 1.0
	# Лишние каски на голове.
	for i in extra_helmets:
		var y := HEAD_TOP * sy + off.y - 6.0 - 7.0 * i
		_draw_helmet(Vector2(off.x + sin(_time * 3.0 + i) * 1.5, y), Palette.WHITE if i % 2 == 0 else Palette.PLAYER1_MARK)
	if pose != "":
		_draw_pose(pose, clampf(pose_t / pose_len, 0.0, 1.0), f, off, sy)
	for d in _drops:
		_draw_drop(d)
	if emote != "":
		_draw_emote(emote, Vector2(0, -98 - 7.0 * extra_helmets))

func _hand(p: Vector2) -> void:
	draw_circle(p, 3.6, Palette.OUTLINE)
	draw_circle(p, 2.6, Palette.SKIN)

func _draw_pose(p: String, k: float, f: float, off: Vector2, sy: float) -> void:
	var t := pose_t
	var face := Vector2(off.x, FACE_Y * sy + off.y)
	var hand := Vector2(off.x, HAND_Y * sy + off.y)
	match p:
		"flinch":
			_hand(face + Vector2(-12, -8 - 4 * sin(k * PI)))
			_hand(face + Vector2(12, -8 - 4 * sin(k * PI)))
		"cover_eyes":
			_hand(face + Vector2(f * 3, 0))
			_hand(face + Vector2(f * 9, -1))
		"cover_head", "hide":
			var top := Vector2(off.x, HEAD_TOP * sy + off.y)
			_hand(top + Vector2(-7, 2))
			_hand(top + Vector2(7, 2))
		"applaud":
			var gap := 2.0 + 5.0 * absf(sin(t * 18.0))
			_hand(hand + Vector2(f * 12 - gap, -6))
			_hand(hand + Vector2(f * 12 + gap, -6))
			if absf(sin(t * 18.0)) < 0.3:
				for a in [-0.6, 0.0, 0.6]:
					var d := Vector2.UP.rotated(a)
					draw_line(hand + Vector2(f * 12, -14) + d * 4, hand + Vector2(f * 12, -14) + d * 8, Palette.WHITE, 1.5)
		"tug":
			var pull := f * 13.0 - f * 4.0 * absf(sin(t * 12.0))
			draw_line(hand + Vector2(pull, 0), hand + Vector2(f * 24, 6), Palette.WOOD_DARK, 3)
			_hand(hand + Vector2(pull, 0))
			_hand(hand + Vector2(pull - f * 5, 1))
		"shiver":
			_hand(face + Vector2(f * 8, 10))
			_hand(face + Vector2(f * 12, 11))
			var puff := fmod(t * 3.0, 1.0)
			var c := Palette.DUST
			c.a = 1.0 - puff
			draw_circle(face + Vector2(f * (16 + puff * 12), 8), 2.0 + puff * 2.0, c)
		"sneeze":
			if k >= 0.5:
				var q := (k - 0.5) / 0.5
				var c := Palette.DUST
				c.a = 1.0 - q
				for i in 4:
					draw_circle(face + Vector2(f * (10 + q * 26 + i * 4), 4 + (i - 1.5) * 4 * q), 3.0 + q * 4.0, c)
		"proud":
			var star := hand + Vector2(-f * 2, -6)
			_draw_sparkle(star, 3.0 + sin(t * 10.0) * 1.5)
		"juggle":
			# Шашка летает над руками, фитиль искрит.
			var arc := absf(sin(k * 3.0 * PI))
			var sp := hand + Vector2(f * 8, -6 - arc * 30.0)
			if k > 0.78:
				sp = hand + Vector2(f * 8, -6 - absf(sin((k - 0.78) * 9.0)) * 12.0)
			draw_set_transform(sp, t * 9.0)
			draw_rect(Rect2(-6, -2.5, 12, 5).grow(1), Palette.OUTLINE)
			draw_rect(Rect2(-6, -2.5, 12, 5), Palette.CRATE)
			draw_set_transform(Vector2.ZERO)
			if fmod(t * 12.0, 1.0) < 0.6:
				draw_circle(sp + Vector2(0, -6), 2.0, Palette.LAMP_GLOW)
			_hand(hand + Vector2(f * 4, -4))
			_hand(hand + Vector2(f * 12, -4))
		"sandwich":
			if k < 0.55:
				var bp := face + Vector2(f * (12 - 3 * minf(k / 0.3, 1.0)), 8)
				draw_rect(Rect2(bp - Vector2(6, 3), Vector2(12, 6)).grow(1), Palette.OUTLINE)
				draw_rect(Rect2(bp - Vector2(6, 3), Vector2(12, 6)), Palette.SANDWICH)
				draw_rect(Rect2(bp - Vector2(6, 0), Vector2(12, 2)), Palette.CACTUS)
				if k > 0.4:
					draw_circle(bp + Vector2(-f * 5, -2), 3.0, Palette.BACKGROUND)   # откусано
				_hand(bp + Vector2(0, 4))
		"whistle", "flex":
			if p == "flex":
				_hand(hand + Vector2(-13, -12 - sin(t * 8.0) * 2))
				_hand(hand + Vector2(13, -12 - sin(t * 8.0) * 2))
		"yawn":
			var c := sin(clampf(k / 0.7, 0.0, 1.0) * PI)
			_hand(Vector2(off.x - 8, HEAD_TOP * sy + off.y - 6 * c))
			_hand(Vector2(off.x + 8, HEAD_TOP * sy + off.y - 6 * c))
		"blueprint":
			if k < 0.8:
				var bp := hand + Vector2(f * 12, -8)
				var r := Rect2(bp - Vector2(11, 8), Vector2(22, 16))
				draw_rect(r.grow(1), Palette.OUTLINE)
				draw_rect(r, Palette.BLUEPRINT)
				var flip := -1.0 if k > 0.45 else 1.0
				# Схема домика: после «переворота» он вверх ногами.
				draw_line(bp + Vector2(-6, 4 * flip), bp + Vector2(0, -4 * flip), Palette.BUILDER_BODY, 1.5)
				draw_line(bp + Vector2(0, -4 * flip), bp + Vector2(6, 4 * flip), Palette.BUILDER_BODY, 1.5)
				draw_line(bp + Vector2(-6, 4 * flip), bp + Vector2(6, 4 * flip), Palette.BUILDER_BODY, 1.5)
				_hand(bp + Vector2(-11, 3))
				_hand(bp + Vector2(11, 3))
		"helmet_slip":
			if k > 0.7 and k < 0.85:
				_hand(Vector2(off.x + f * 6, HEAD_TOP * sy + off.y + 4))
		"measure":
			var length := 0.0
			if k < 0.55:
				length = 46.0 * (k / 0.55)
			elif k < 0.62:
				length = 46.0 * (1.0 - (k - 0.55) / 0.07)
			var base := hand + Vector2(f * 10, -2)
			draw_rect(Rect2(base - Vector2(4, 4), Vector2(8, 8)).grow(1), Palette.OUTLINE)
			draw_rect(Rect2(base - Vector2(4, 4), Vector2(8, 8)), Palette.SIGN)
			if length > 0.0:
				draw_line(base + Vector2(f * 4, 0), base + Vector2(f * (4 + length), 0), Palette.SIGN, 2)
				for i in int(length / 6.0):
					var x := base.x + f * (6 + i * 6)
					draw_line(Vector2(x, base.y - 1), Vector2(x, base.y + 1), Palette.OUTLINE, 1)
			_hand(base)
		"doodle":
			# На земле перед героем появляется рисунок домика.
			var g := Vector2(f * 26, -2)
			var pts := [g + Vector2(-8, 0), g + Vector2(-8, -8), g + Vector2(0, -14), g + Vector2(8, -8), g + Vector2(8, 0), g + Vector2(-8, 0)]
			var n := int(clampf(k / 0.8, 0.0, 1.0) * (pts.size() - 1))
			for i in n:
				draw_line(pts[i], pts[i + 1], Palette.WHITE, 1.5)
			if k < 0.8:
				_hand(pts[mini(n + 1, pts.size() - 1)] + Vector2(0, -3))

		"nose_pick":
			# Ручка кирки у носа (кирка в руке, рукоять вверх).
			var nose := face + Vector2(f * 9, 2)
			var dig := sin(t * 14.0) * 1.5 if k < 0.8 else 0.0
			draw_line(hand + Vector2(f * 10, 4), nose + Vector2(0, dig), Palette.WOOD_DARK, 2.5)
			_hand(hand + Vector2(f * 10, 4))
		"scratch":
			# Снял каску и чешет ею затылок.
			var top := Vector2(off.x, HEAD_TOP * sy + off.y)
			var sp := top + Vector2(-f * 8, 6 + sin(t * 16.0) * 3.0)
			_draw_helmet(sp, Palette.DEMOLISHER_HELMET)
			_hand(sp + Vector2(0, 4))
		"match_burn":
			var mp := hand + Vector2(f * 12, -10)
			if k < 0.55:
				draw_line(mp, mp + Vector2(0, -8), Palette.WOOD, 1.5)
				var fl := Palette.LAMP_GLOW if fmod(t * 14.0, 1.0) < 0.6 else Palette.SPARK
				draw_circle(mp + Vector2(0, -10 + 4.0 * k), 3.0, fl)   # огонёк ползёт к пальцам
			_hand(mp + Vector2(0, 2) + (Vector2(sin(t * 30.0) * 4.0, 0) if k > 0.55 else Vector2.ZERO))
		"nap":
			_hand(hand + Vector2(-4, 6))
			_hand(hand + Vector2(4, 6))
		"admire":
			# Держит шашку перед собой и сияет.
			var dp := hand + Vector2(f * 12, -8)
			draw_rect(Rect2(dp - Vector2(6, 2.5), Vector2(12, 5)).grow(1), Palette.OUTLINE)
			draw_rect(Rect2(dp - Vector2(6, 2.5), Vector2(12, 5)), Palette.CRATE)
			_draw_sparkle(dp + Vector2(f * 4, -6), 2.0 + absf(sin(t * 8.0)) * 2.0)
			_hand(dp + Vector2(-f * 5, 3))
			_hand(dp + Vector2(f * 5, 3))
		"level_tool":
			# Ватерпас на вытянутых руках, пузырёк убегает к краю.
			var lp := hand + Vector2(f * 10, -6)
			var r := Rect2(lp - Vector2(14, 3), Vector2(28, 6))
			draw_rect(r.grow(1), Palette.OUTLINE)
			draw_rect(r, Palette.SIGN)
			var bub := lp + Vector2(f * 10.0 * clampf(k / 0.6, 0.0, 1.0), 0)
			draw_circle(bub, 2.2, Palette.CACTUS.lightened(0.4))
			_hand(lp + Vector2(-12, 3))
			_hand(lp + Vector2(12, 3))
		"count_planks":
			# Пальцы по одному: 1, 2, 3... и сбился.
			var n := clampi(int(k / 0.15), 0, 4)
			var hp := face + Vector2(f * 12, -4)
			_hand(hp)
			for i in mini(n, 3):
				draw_line(hp + Vector2(-3 + i * 3, -2), hp + Vector2(-3 + i * 3, -7), Palette.SKIN, 1.5)
		"tea":
			# Термос и кружка; пар столбиком, на «обжёгся» кружка дрожит.
			var cp := hand + Vector2(f * 12, -4)
			draw_rect(Rect2(cp - Vector2(4, 5), Vector2(8, 9)).grow(1), Palette.OUTLINE)
			draw_rect(Rect2(cp - Vector2(4, 5), Vector2(8, 9)), Palette.WHITE)
			for i in 3:
				var q := fmod(t * 1.5 + i * 0.33, 1.0)
				draw_circle(cp + Vector2(sin(q * 9.0 + i) * 2.0, -8 - q * 14.0), 1.5 + q * 2.0, Color(Palette.WHITE, 0.6 * (1.0 - q)))
			_hand(cp + Vector2(-f * 5, 1))
			if k < 0.5:
				var th := hand + Vector2(-f * 6, -2)
				draw_rect(Rect2(th - Vector2(3, 8), Vector2(6, 12)), Palette.PLAYER1_MARK)   # термос
		"polish":
			# Каска в руках, тряпочка кругами, в конце — блик.
			var hp := hand + Vector2(f * 12, -6)
			_draw_helmet(hp, Palette.BUILDER_HELMET)
			_hand(hp + Vector2(cos(t * 14.0) * 5.0, 3 + sin(t * 14.0) * 2.0))
			if k > 0.6 and k < 0.8:
				_draw_sparkle(hp + Vector2(0, -4), 6.0 * sin((k - 0.6) / 0.2 * PI))
		"hammer_thumb":
			var nail := hand + Vector2(f * 14, -4)
			draw_line(nail, nail + Vector2(f * 6, 0), Palette.STONE.lightened(0.3), 1.5)
			_hand(nail)
			var swing := absf(sin(t * 7.0)) if k < 0.7 else 0.0
			var hp := hand + Vector2(f * 6, -14 + 8.0 * swing)
			draw_line(hp, hp + Vector2(0, -8), Palette.WOOD_DARK, 2.0)
			draw_rect(Rect2(hp + Vector2(-4, -12), Vector2(8, 4)), Palette.STONE)
			_hand(hp)

func _draw_drop(d: Dictionary) -> void:
	var p := to_local(d.p)
	var a := 1.0
	if d.get("rest", false):
		a = clampf(1.0 - (d.t - 1.8) / 0.7, 0.0, 1.0)
	draw_set_transform(p, d.rot)
	match d.kind:
		"sandwich":
			draw_rect(Rect2(-6, -3, 12, 6).grow(1), Color(Palette.OUTLINE, a))
			draw_rect(Rect2(-6, -3, 12, 6), Color(Palette.SANDWICH, a))
			draw_rect(Rect2(-6, 0, 12, 2), Color(Palette.CACTUS, a))
		"blueprint":
			draw_rect(Rect2(-10, -2, 20, 4).grow(1), Color(Palette.OUTLINE, a))
			draw_rect(Rect2(-10, -2, 20, 4), Color(Palette.BLUEPRINT, a))
	draw_set_transform(Vector2.ZERO)
	if d.kind == "helmet":
		_draw_helmet(p, Color(Palette.WHITE, a))

func _draw_helmet(at: Vector2, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 9:
		var ang := PI + PI * i / 8.0
		pts.append(at + Vector2(cos(ang) * 9.0, sin(ang) * 7.0))
	draw_colored_polygon(pts, c)
	pts.append(pts[0])
	draw_polyline(pts, Palette.OUTLINE, 1.0)
	draw_rect(Rect2(at + Vector2(-11, -1), Vector2(22, 2)), c.darkened(0.25))

func _draw_sparkle(p: Vector2, r: float) -> void:
	draw_line(p + Vector2(-r, 0), p + Vector2(r, 0), Palette.WHITE, 1.5)
	draw_line(p + Vector2(0, -r), p + Vector2(0, r), Palette.WHITE, 1.5)

## Значок-эмоция в «пузыре» (без слов).
func _draw_emote(kind: String, at: Vector2) -> void:
	var k := emote_t / maxf(emote_len, 0.01)
	var pop := minf(emote_t * 8.0, 1.0)            # пузырь «выпрыгивает»
	var fade := 1.0 - maxf(k - 0.8, 0.0) / 0.2
	var s := 0.6 + 0.4 * pop
	var p := at + Vector2(0, -sin(_time * 5.0) * 1.5)
	draw_set_transform(p, 0.0, Vector2(s, s))
	var bubble := Rect2(-10, -10, 20, 18)
	draw_rect(bubble.grow(1), Color(Palette.OUTLINE, fade))
	draw_rect(bubble, Color(Palette.WHITE, fade))
	draw_colored_polygon(PackedVector2Array([Vector2(-3, 8), Vector2(3, 8), Vector2(0, 13)]), Color(Palette.WHITE, fade))
	var ink := Color(Palette.OUTLINE, fade)
	var font := ThemeDB.fallback_font
	match kind:
		"!":
			draw_rect(Rect2(-1.5, -7, 3, 9), Color(Palette.STAY_MARK, fade))
			draw_rect(Rect2(-1.5, 4, 3, 2.5), Color(Palette.STAY_MARK, fade))
		"?":
			draw_string(font, Vector2(-4, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
		"...":
			for i in 3:
				draw_circle(Vector2(-5 + i * 5, 2), 1.6, ink)
		"skull":
			draw_circle(Vector2(0, -2), 6.0, ink)
			draw_rect(Rect2(-3.5, 2, 7, 4), ink)
			draw_circle(Vector2(-2.5, -2), 1.6, Color(Palette.WHITE, fade))
			draw_circle(Vector2(2.5, -2), 1.6, Color(Palette.WHITE, fade))
		"stars":
			for i in 3:
				var a := _time * 6.0 + TAU * i / 3.0
				_draw_star(Vector2(cos(a) * 6.0, sin(a) * 3.0), 3.0, Color(Palette.COIN, fade))
		"heart":
			draw_circle(Vector2(-3, -2), 3.5, Color(Palette.RUBBER_BAND, fade))
			draw_circle(Vector2(3, -2), 3.5, Color(Palette.RUBBER_BAND, fade))
			draw_colored_polygon(PackedVector2Array([Vector2(-6.3, -1), Vector2(6.3, -1), Vector2(0, 6)]), Color(Palette.RUBBER_BAND, fade))
		"notes":
			for i in 2:
				var x := -4.0 + i * 7.0
				var y := sin(_time * 6.0 + i) * 1.5
				draw_circle(Vector2(x, 3 + y), 2.2, ink)
				draw_line(Vector2(x + 2, 3 + y), Vector2(x + 2, -6 + y), ink, 1.2)
		"sweat":
			draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(-3.5, 1), Vector2(3.5, 1)]), Color(Palette.PLAYER2_MARK, fade))
			draw_circle(Vector2(0, 2), 3.6, Color(Palette.PLAYER2_MARK, fade))
		"zzz":
			draw_string(font, Vector2(-7, 5), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
			draw_string(font, Vector2(-1, 1), "Z", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
		"coin":
			Budget.draw_coin(self, Vector2(0, -1), 1.0, _time)
		"anger":
			for a in 4:
				var d := Vector2.RIGHT.rotated(a * PI / 2.0 + PI / 4.0)
				draw_line(d * 2.0, d * 6.5, Color(Palette.STAY_MARK, fade), 2.0)
	draw_set_transform(Vector2.ZERO)

func _draw_star(p: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + PI * i / 5.0
		pts.append(p + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, c)
