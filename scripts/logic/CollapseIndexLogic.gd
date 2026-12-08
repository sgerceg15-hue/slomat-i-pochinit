## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Этап 15. «Индекс Обрушения» (GDD, раздел 9 и 7J3): шкала 0–100, растёт, когда в шахте
## неспокойно (взрывы, звенья цепочек, обрушения, тряска потолка), и медленно спадает,
## когда всё тихо. Стрелка-каска подпрыгивает и трясётся при росте; на максимуме
## каска улетает — событие "max" (адаптер показывает «внеплановое обрушение»:
## тряску и пыль), после чего индекс сбрасывается до after_max.
## Сколько добавляет каждое событие — cfg (data/ui.json, раздел collapse_index).
##
## События из tick/add: {"type": "max"} — индекс дошёл до 100.
class_name CollapseIndexLogic
extends RefCounted

var cfg := {
	"explosion": 8.0, "chain_link": 3.0, "collapse": 4.0, "shaking": 2.0,
	"decay": 4.0,         # в секунду, когда тихо
	"calm_after": 2.5,    # через сколько секунд тишины начинает спадать
	"after_max": 40.0,    # до скольки сбрасывается после «внепланового обрушения»
	"max_cooldown": 6.0,  # не чаще раза в столько секунд
	"kick": 0.35,         # сколько секунд стрелка трясётся после роста
}
var value := 0.0
## Сколько секунд прошло с последнего роста.
var calm := 0.0
## Тряска стрелки (секунды, убывает).
var kick := 0.0
## Сколько раз случилось «внеплановое обрушение».
var maxed := 0
var _cooldown := 0.0
var _pending: Array[Dictionary] = []

func configure(d: Dictionary) -> CollapseIndexLogic:
	cfg.merge(d, true)
	return self

## Случилось событие kind (explosion, chain_link, collapse, shaking), times раз.
func add(kind: String, times: int = 1) -> void:
	var amount := float(cfg.get(kind, 0.0)) * times
	if amount <= 0.0:
		return
	value = minf(value + amount, 100.0)
	calm = 0.0
	kick = float(cfg.kick)
	if value >= 100.0 and _cooldown <= 0.0:
		maxed += 1
		_cooldown = float(cfg.max_cooldown)
		value = float(cfg.after_max)
		_pending.append({"type": "max"})

func tick(delta: float) -> Array[Dictionary]:
	calm += delta
	kick = maxf(kick - delta, 0.0)
	_cooldown = maxf(_cooldown - delta, 0.0)
	if calm >= float(cfg.calm_after):
		value = maxf(value - float(cfg.decay) * delta, 0.0)
	var out := _pending
	_pending = []
	return out

## Доля 0..1 (для стрелки).
func fraction() -> float:
	return value / 100.0
