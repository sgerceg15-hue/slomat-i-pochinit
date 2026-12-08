## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Этап 15. Отчёт об эффективности после комнаты — без слов (GDD 7D):
##   - столбик «обрушено» растёт к линии «план»; перевыполнили — пробивает линию
##     и улетает за рамку;
##   - Подрывник в углу гордо раздувается (чем больше обрушено, тем сильнее),
##     Строитель закрывает лицо руками, если были штрафы;
##   - звёздочки: сначала горят все три, потом лишние осыпаются по одной, пока
##     не останется заслуженное число (1–3);
##   - в конце на документ падает печать «палец вверх»; при одной звезде палец
##     ломается и падает.
## Всё — функция времени: state_at(t) возвращает, что рисовать в момент t
## (рисует адаптер scripts/ui/ReportCard.gd). Так отчёт легко проверять и переносить.
class_name ReportLogic
extends RefCounted

var cfg := {
	"bar_time": 1.2,      # за сколько секунд столбик дорастает
	"escape_time": 0.5,   # сколько летит улетающий столбик
	"star_from": 1.4,     # когда начинают осыпаться звёзды
	"star_every": 0.35,   # одна звезда за столько секунд
	"stamp_at": 2.4,      # когда падает печать
	"stamp_fall": 0.25,
	"break_after": 0.45,  # через сколько после печати ломается палец (одна звезда)
	"length": 3.4,        # длина отчёта (дальше — можно уходить)
	"plan_default": 25,   # план «обрушить блоков», если у комнаты нет своего
}
## Итоги комнаты: {stars, coins, fines, destroyed, plan, secrets_found, secrets_total}.
var stats := {}

func configure(d: Dictionary) -> ReportLogic:
	cfg.merge(d, true)
	return self

func setup(s: Dictionary) -> ReportLogic:
	stats = s.duplicate()
	if int(stats.get("plan", 0)) <= 0:
		stats["plan"] = int(cfg.plan_default)
	stats["stars"] = clampi(int(stats.get("stars", 3)), 0, 3)
	return self

## Во сколько раз перевыполнен план (1.0 — ровно план).
func ratio() -> float:
	return float(stats.get("destroyed", 0)) / float(maxi(int(stats.plan), 1))

## Когда последняя звезда закончит осыпаться.
func stars_done_at() -> float:
	return float(cfg.star_from) + (3 - int(stats.stars)) * float(cfg.star_every)

func state_at(t: float) -> Dictionary:
	var r := ratio()
	var grow := clampf(t / float(cfg.bar_time), 0.0, 1.0)
	grow = 1.0 - pow(1.0 - grow, 2.0)   # быстро растёт, плавно замедляется
	var s := {}
	# Столбик: показываем до 1,15 плана; если план перевыполнен — улетает вверх.
	s.bar = minf(r, 1.15) * grow
	s.over = r > 1.0
	s.escape = 0.0
	if r > 1.0 and t > float(cfg.bar_time):
		s.escape = clampf((t - float(cfg.bar_time)) / float(cfg.escape_time), 0.0, 1.0)
	# Звёзды: горят все, лишние осыпаются по одной.
	var lost := 0
	var crumble := 0.0
	var extra := 3 - int(stats.stars)
	if t >= float(cfg.star_from) and extra > 0:
		var k := (t - float(cfg.star_from)) / float(cfg.star_every)
		lost = mini(int(k), extra)
		crumble = (k - floorf(k)) if lost < extra else 0.0
	s.stars_lit = 3 - lost
	s.crumbling = crumble   # 0..1 — как далеко упала очередная звезда
	# Печать.
	var st := float(cfg.stamp_at)
	s.stamp = clampf((t - st) / float(cfg.stamp_fall), 0.0, 1.0) if t >= st else 0.0
	s.thumb_broken = int(stats.stars) <= 1 and t >= st + float(cfg.break_after)
	# Герои в углу.
	s.puff = clampf(r, 0.0, 2.0) * 0.5 * grow          # Подрывник раздувается
	s.facepalm = int(stats.get("fines", 0)) > 0 and t >= float(cfg.bar_time) * 0.5
	s.done = t >= float(cfg.length)
	return s
