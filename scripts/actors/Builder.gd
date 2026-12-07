## Строитель (Гвоздев): медленнее Бахлана и прыгает ниже (docs/GDD.md, раздел 3).
## Кирка у него медленная и камень не берёт, динамит слабый (scripts/actors/Miner.gd).
## Этап 6: кнопка «строить» (Shift / RB), тратит дерево из общего запаса:
##   - впереди яма (нет пола) — кусок моста над ней (1 дерево); если там уже
##     мост, он наращивается дальше (до Supports.BRIDGE_REACH досок от героя);
##   - иначе — крепь от пола до потолка перед собой (2 дерева);
##   - с зажатым «вниз» — лестница в своём столбце до ближайшего уступа (2 дерева).
## Если поставить нельзя или не хватает дерева — «!» над головой.
class_name Builder
extends Miner

func _build() -> void:
	if tool_held("down"):
		_build_ladder()
		return
	var fr := feet_row()
	var fc := front_col()
	var floor_ahead := Vector2i(fc, fr + 1)
	if not level.is_solid(floor_ahead):
		# Впереди яма: кладём доску, а если там уже мост — наращиваем его дальше.
		var c := floor_ahead
		for i in Supports.BRIDGE_REACH:
			if supports.kind(c) != "bridge":
				break
			c += Vector2i(facing, 0)
		_build_bridge(c)
	else:
		_build_prop(fc, fr)

func _build_bridge(c: Vector2i) -> void:
	if not supports.can_bridge(c) or not _pay_wood(Supports.COST.bridge):
		_fail()
		return
	supports.add_bridge(c)
	_built("bridge")

func _build_prop(fc: int, fr: int) -> void:
	var cells := supports.prop_cells(fc, fr)
	if cells.is_empty():
		# Перед носом стена — ставим крепь в своём столбце.
		cells = supports.prop_cells(floori(global_position.x / Palette.TILE), fr)
	if cells.is_empty() or not _pay_wood(Supports.COST.prop):
		_fail()
		return
	supports.add_prop(cells)
	_built("prop")

func _build_ladder() -> void:
	var col := floori(global_position.x / Palette.TILE)
	var cells := supports.ladder_cells(col, feet_row(), facing)
	if cells.is_empty() or not _pay_wood(Supports.COST.ladder):
		_fail()
		return
	supports.add_ladder(cells)
	_built("ladder")
