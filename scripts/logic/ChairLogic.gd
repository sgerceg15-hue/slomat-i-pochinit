## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Офисные кресла на колёсиках (этап 12в; GDD, раздел 5, комната 10 «Совещание»;
## 7K №11 «стол переговоров разлетается, кресла катятся как кегли»).
## Кресло стоит на полу и катается: герой на ходу его пинает; взрыв толкает (и ломает,
## если близко — штраф за порчу имущества); разогнанное кресло сбивает героя с ног
## и передаёт скорость другому креслу (кегли). Кресло катится, пока не остановит
## трение, отскакивает от стен, падает с края.
## Позиции — в пикселях (pos — середина низа кресла). Клетка — cfg.tile пикселей.
##
## Мир: world.is_solid(cell) -> bool.
## Герои передаются в tick списком {id, pos (ноги), vel}.
##
## События: {"type": "kick", "chair", "hero"}, {"type": "bowl", "chair", "hero", "dir"},
##   {"type": "clack", "a", "b"} (кресло ударило кресло), {"type": "bump", "chair"} (в стену),
##   {"type": "broken", "chair", "pos"}.
class_name ChairLogic
extends RefCounted

var cfg := {
	"tile": 32.0,
	"half": 10.0,          # половина ширины кресла
	"height": 26.0,
	"gravity": 1400.0,
	"friction": 220.0,     # торможение на полу, px/с²
	"bounce": 0.55,        # сколько скорости остаётся после стены
	"kick": 1.25,          # пинок: скорость кресла = скорость героя × kick
	"bowl_speed": 150.0,   # с такой скорости кресло сбивает героя
	"push": 520.0,         # скорость от взрыва в центре
	"push_reach": 1.7,     # толкает дальше радиуса взрыва во столько раз
	"break_k": 0.6,        # ломается, если ближе radius × break_k
	"max_speed": 560.0,
}
## Кресла: {id, pos: Vector2, vel: Vector2, state: "ok" | "broken", spin, kick_cd}.
var chairs: Array[Dictionary] = []

func configure(d: Dictionary) -> ChairLogic:
	cfg.merge(d, true)
	return self

func add_chair(pos: Vector2) -> int:
	chairs.append({"id": chairs.size(), "pos": pos, "vel": Vector2.ZERO, "state": "ok", "spin": 0.0, "kick_cd": 0.0})
	return chairs.size() - 1

func ok_chairs() -> Array:
	return chairs.filter(func(c): return c.state == "ok")

func _cell(p: Vector2) -> Vector2i:
	var t: float = cfg.tile
	return Vector2i(floori(p.x / t), floori(p.y / t))

func _on_floor(c: Dictionary, world) -> bool:
	return world.is_solid(_cell(c.pos + Vector2(0, 1)))

## Взрыв в точке at радиусом radius.
func blast(at: Vector2, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in chairs:
		if c.state != "ok":
			continue
		var center: Vector2 = c.pos + Vector2(0, -float(cfg.height) * 0.5)
		var d := center - at
		var dist := d.length()
		var reach: float = radius * float(cfg.push_reach)
		if dist > reach:
			continue
		if dist <= radius * float(cfg.break_k):
			c.state = "broken"
			out.append({"type": "broken", "chair": c.id, "pos": c.pos})
			continue
		var dir := (d.normalized() if dist > 1.0 else Vector2.UP) + Vector2(0, -0.5)
		c.vel += dir.normalized() * float(cfg.push) * (1.0 - dist / reach)
	return out

func tick(delta: float, world, heroes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var half: float = cfg.half
	var maxv: float = cfg.max_speed
	for c in chairs:
		if c.state != "ok":
			continue
		c.kick_cd = maxf(c.kick_cd - delta, 0.0)
		c.vel.x = clampf(c.vel.x, -maxv, maxv)
		# По горизонтали: стена — отскок.
		var nx: float = c.pos.x + c.vel.x * delta
		var side := signf(c.vel.x)
		if side != 0.0 and world.is_solid(_cell(Vector2(nx + side * half, c.pos.y - 6.0))):
			if absf(c.vel.x) > 60.0:
				out.append({"type": "bump", "chair": c.id})
			c.vel.x = -c.vel.x * float(cfg.bounce)
		else:
			c.pos.x = nx
		# По вертикали: падение и приземление на пол.
		if _on_floor(c, world) and c.vel.y >= 0.0:
			c.vel.y = 0.0
			c.vel.x = move_toward(c.vel.x, 0.0, float(cfg.friction) * delta)
		else:
			c.vel.y = minf(c.vel.y + float(cfg.gravity) * delta, 900.0)
			var ny: float = c.pos.y + c.vel.y * delta
			var t: float = cfg.tile
			if c.vel.y > 0.0 and world.is_solid(_cell(Vector2(c.pos.x, ny))):
				c.pos.y = floorf(ny / t) * t
				c.vel.y = 0.0
			elif c.vel.y < 0.0 and world.is_solid(_cell(Vector2(c.pos.x, ny - float(cfg.height)))):
				c.vel.y = 0.0
			else:
				c.pos.y = ny
		c.spin += c.vel.x * delta / 9.0
	out.append_array(_chair_hits())
	out.append_array(_hero_hits(heroes))
	return out

## Кресло в кресло: скорости меняются местами (как кегли одинаковой массы).
func _chair_hits() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list := ok_chairs()
	var w: float = float(cfg.half) * 2.0
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a: Dictionary = list[i]
			var b: Dictionary = list[j]
			var dx: float = b.pos.x - a.pos.x
			if absf(dx) >= w or absf(b.pos.y - a.pos.y) > 16.0:
				continue
			var closing: float = (a.vel.x - b.vel.x) * signf(dx if dx != 0.0 else 1.0)
			if closing <= 0.0:
				continue
			var t: float = a.vel.x
			a.vel.x = b.vel.x
			b.vel.x = t
			# Разводим, чтобы не слиплись.
			var push := (w - absf(dx)) * 0.5 * signf(dx if dx != 0.0 else 1.0)
			a.pos.x -= push
			b.pos.x += push
			out.append({"type": "clack", "a": a.id, "b": b.id})
	return out

func _hero_hits(heroes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in ok_chairs():
		for h in heroes:
			var dx: float = h.pos.x - c.pos.x
			if absf(dx) > float(cfg.half) + 10.0 or absf(h.pos.y - c.pos.y) > 30.0:
				continue
			var dir := signf(dx) if dx != 0.0 else 1.0
			if absf(c.vel.x) >= float(cfg.bowl_speed) and signf(c.vel.x) == dir:
				out.append({"type": "bowl", "chair": c.id, "hero": h.id, "dir": dir})
				c.vel.x *= 0.3
			elif c.kick_cd <= 0.0 and absf(h.vel.x) > 30.0 and signf(h.vel.x) == -dir:
				c.vel.x = h.vel.x * float(cfg.kick)
				c.kick_cd = 0.4
				out.append({"type": "kick", "chair": c.id, "hero": h.id})
	return out
