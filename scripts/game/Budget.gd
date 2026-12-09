## «Бюджет подразделения» (docs/GDD.md, раздел 6): отчётные монеты и штрафы
## комнаты. Это только оценка эффективности: штрафы НИКОГДА не отнимают
## материалы (дерево, камень, шашки — они в scripts/game/Stock.gd) и не мешают
## пройти комнату. Монеты и штрафы считаются заново в каждой комнате;
## при перезапуске комнаты обнуляются (docs/decisions.md, этап 6б).
##   Монеты «$» лежат в комнате, их подбирает любой герой.
##   Штрафы: обрушение (за каждый рухнувший блок), порча имущества (сломанная
##   крепь, мост, лестница), «увольнение» героя (этап 9), враги (этап 11):
##   бланк крота-прораба «foreman» и сломанные счёты аудитора «audit».
##   Этап 12: неудачная «Форма 27-Б» «form» (scripts/world/Machines.gd).
class_name Budget
extends Node2D

signal coins_changed(total: int)
signal fined(reason: String, amount: int, total: int)
## Этап 6в: монету подобрал герой (для гэгов).
signal coin_taken(hero: Node, at: Vector2)

## Сколько стоит в штрафах каждое нарушение.
## Этап 9: "fired" — героя «уволили» (мораль на нуле).
## Этап 11: "foreman" — бланк крота-прораба, "audit" — сломанные счёты аудитора
## (сумму обычно задаёт сам враг, свойство fine в Tiled).
## Этап 12: "form" — неудачная «Форма 27-Б» (бланк сгорел или самолётиком прорабу в лицо).
const FINE_COST := {"collapse": 1, "property": 2, "fired": 3, "foreman": 2, "audit": 3, "form": 1, "remodel": 1}
## Монета на полу подбирается, если герой ближе этого.
const PICK_RADIUS := 24.0

var coins := 0
var fines := 0
## Сколько раз за комнату пользовались аварийным ящиком (для отчёта, без штрафа).
var crate_uses := 0
## Подробно: причина → сумма штрафов.
var fine_log := {}
## Монеты на полу: массив {pos (центр), taken}.
var coin_items: Array[Dictionary] = []
var heroes: Array = []
var _time := 0.0
var _sfx: SfxBank

func setup(level: LevelLoader, hero_list: Array) -> void:
	heroes = hero_list
	z_index = 3
	for cell in level.markers.get("$", []):
		coin_items.append({"pos": level.cell_center(cell) + Vector2(0, 6), "taken": false})
	_sfx = SfxBank.new().setup(["pickup"], -8.0)
	add_child(_sfx)

func add_coins(n: int) -> void:
	coins += n
	coins_changed.emit(coins)

## Выписать штраф. Влияет только на рейтинг. cost — своя цена (иначе из FINE_COST).
func fine(reason: String, times: int = 1, cost: int = -1) -> void:
	var amount := (cost if cost >= 0 else int(FINE_COST.get(reason, 1))) * times
	if amount <= 0:
		return
	fines += amount
	fine_log[reason] = int(fine_log.get(reason, 0)) + amount
	fined.emit(reason, amount, fines)

## Рейтинг комнаты, 1–3 звезды: монеты минус штрафы.
## 3 — без штрафов (или монеты их перекрыли), 2 — немного штрафов, 1 — много.
func rating() -> int:
	var score := coins - fines
	if fines == 0 or score >= 0:
		return 3
	if score >= -5:
		return 2
	return 1

func coins_left() -> int:
	var n := 0
	for c in coin_items:
		if not c.taken:
			n += 1
	return n

func _physics_process(delta: float) -> void:
	_time += delta
	for c in coin_items:
		if c.taken:
			continue
		for h in heroes:
			if is_instance_valid(h) and (h.global_position + Vector2(0, -20)).distance_to(c.pos) <= PICK_RADIUS:
				c.taken = true
				add_coins(1)
				coin_taken.emit(h, c.pos)
				if _sfx:
					_sfx.play("pickup", 1.4)
				break
	queue_redraw()

func _draw() -> void:
	for c in coin_items:
		if not c.taken:
			draw_coin(self, c.pos + Vector2(0, sin(_time * 3.0 + c.pos.x) * 2.0), 1.0, _time)

## Значок отчётной монеты (его же рисует HUD): кругляш с буквой «о».
static func draw_coin(ci: CanvasItem, at: Vector2, s: float = 1.0, t: float = 0.0) -> void:
	var w := absf(cos(t * 2.0)) * 0.6 + 0.4   # монета «крутится»
	if ObjectArt.draw_scaled(ci, "coin", at, Vector2(w * s, s)):
		return
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		pts.append(at + Vector2(cos(a) * 6.0 * w, sin(a) * 6.0) * s)
	ci.draw_colored_polygon(pts, Palette.COIN)
	pts.append(pts[0])
	ci.draw_polyline(pts, Palette.OUTLINE, 1.0)
	ci.draw_rect(Rect2(at + Vector2(-1, -3) * s, Vector2(2, 6) * s), Palette.COIN.darkened(0.35))

## Значок штрафа: розовый штамп-печать.
static func draw_fine(ci: CanvasItem, at: Vector2, s: float = 1.0) -> void:
	ci.draw_rect(Rect2(at + Vector2(-6, 1) * s, Vector2(12, 5) * s).grow(1), Palette.OUTLINE)
	ci.draw_rect(Rect2(at + Vector2(-6, 1) * s, Vector2(12, 5) * s), Palette.FINE)
	ci.draw_rect(Rect2(at + Vector2(-2, -7) * s, Vector2(4, 8) * s).grow(1), Palette.OUTLINE)
	ci.draw_rect(Rect2(at + Vector2(-2, -7) * s, Vector2(4, 8) * s), Palette.FINE.darkened(0.3))
