## Подрывник (Бахлан): быстрее и прыгает выше Строителя (docs/GDD.md, раздел 3).
## Кирка и динамит — в scripts/actors/Miner.gd (у Бахлана они «полные»).
## Этап 6: одна хрупкая доска (Shift / RB) — ставится перед собой как ступенька
## (или над ямой впереди), держится Supports.FRAGILE_TIME секунд и рассыпается.
## Бесплатно, но доска одна: новая заменяет старую.
## Пинок появится вместе с бочками и ящиками (этап 8).
class_name Demolisher
extends Miner

func _build() -> void:
	var fr := feet_row()
	var fc := front_col()
	var gap := Vector2i(fc, fr + 1)
	var step := Vector2i(fc, fr)
	var own := Vector2i(floori(global_position.x / Palette.TILE), fr)
	for c in [gap, step, own]:
		if supports.is_free(c) and (c != gap or not level.is_solid(gap)):
			if supports.place_fragile(c):
				_built("fragile")
				return
	_fail()
