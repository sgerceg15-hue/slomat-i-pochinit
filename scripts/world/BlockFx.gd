## Как блоки реагируют на удары (этап 4): трещины по мере потери прочности
## (3 стадии), белая вспышка при ударе, искры, крошки и звук по материалу.
## Это заглушка: на этапе 5 трещины заменятся картинками из тайлсета.
class_name BlockFx
extends Node2D

const FLASH_TIME := 0.08

var level: LevelLoader
var _flash := {}   # клетка → оставшееся время вспышки
var _sfx: SfxBank

func setup(lvl: LevelLoader) -> void:
	level = lvl
	z_index = 1
	_sfx = SfxBank.new().setup(["thud", "knock", "clink", "crumble"], -8.0)
	add_child(_sfx)
	level.block_damaged.connect(_on_damaged)
	level.block_broken.connect(_on_broken)
	level.block_resisted.connect(_on_resisted)

## Стадия трещин: 0 — целый, 1–3 — всё сильнее треснувший.
static func crack_stage(hp: int, max_hp: int) -> int:
	if max_hp <= 0 or hp >= max_hp:
		return 0
	return clampi(ceili(3.0 * (1.0 - float(hp) / max_hp)), 1, 3)

func _on_damaged(cell: Vector2i, type_name: String, _hp_left: int) -> void:
	_flash[cell] = FLASH_TIME
	_sfx.play(Blocks.def(type_name).sound, randf_range(0.9, 1.1))
	Sparks.spawn(self, level.cell_center(cell), Blocks.def(type_name).color.lightened(0.2), Vector2.ZERO, 4)
	queue_redraw()

func _on_broken(cell: Vector2i, type_name: String, cause: String, _from: Vector2) -> void:
	_flash.erase(cell)
	if cause == "pickaxe":
		_sfx.play(Blocks.def(type_name).sound, randf_range(0.8, 0.95))
	_sfx.play("crumble", randf_range(0.9, 1.2))
	queue_redraw()

func _on_resisted(cell: Vector2i, _type_name: String) -> void:
	_flash[cell] = FLASH_TIME
	_sfx.play("clink", randf_range(1.1, 1.3))
	Sparks.spawn(self, level.cell_center(cell), Color("ffd66b"), Vector2.ZERO, 8)
	queue_redraw()

func _process(delta: float) -> void:
	if _flash.is_empty():
		return
	for c in _flash.keys():
		_flash[c] -= delta
		if _flash[c] <= 0.0:
			_flash.erase(c)
	queue_redraw()

## Перерисовать трещины (зовёт ExplosionSystem после массового урона).
func refresh() -> void:
	queue_redraw()

func _draw() -> void:
	if level == null:
		return
	var T := float(Palette.TILE)
	for cell in level.damage_hp:
		var t: String = level.cells.get(cell, "")
		var stage := crack_stage(level.damage_hp[cell], Blocks.max_hp(t))
		if stage > 0:
			_draw_cracks(Vector2(cell) * T, stage, hash(cell), Color(Palette.OUTLINE, 0.85))
	for cell in _flash:
		var a: float = _flash[cell] / FLASH_TIME
		draw_rect(Rect2(Vector2(cell) * T, Vector2(T, T)), Color(1, 1, 1, 0.55 * a))

# Ломаные трещины: каждая стадия добавляет ещё одну, рисунок постоянный для клетки.
func _draw_cracks(origin: Vector2, stage: int, seed_value: int, c: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var T := float(Palette.TILE)
	var center := origin + Vector2(T, T) * 0.5 + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
	for i in stage * 2:
		var ang := rng.randf() * TAU
		var p := center
		var steps := 2 + stage
		for s in steps:
			ang += rng.randf_range(-0.7, 0.7)
			var q := p + Vector2(cos(ang), sin(ang)) * rng.randf_range(3.0, 6.0)
			q = q.clamp(origin + Vector2(1, 1), origin + Vector2(T - 1, T - 1))
			draw_line(p, q, c, 2.0 if s < 2 else 1.0)
			p = q
	if stage == 3:
		# Сильно треснувший блок «проседает»: тёмная кромка снизу.
		draw_rect(Rect2(origin + Vector2(0, T - 3), Vector2(T, 3)), Color(c, 0.6))
