## Этап 9. «Моральное состояние» героев (docs/GDD.md, раздел 4 и раздел 7A).
##
## Здоровья в привычном виде нет: у каждого героя шкала 0–100.
##   Взрыв рядом — от 15 (на краю толчка) до 60 (в самом центре).
##   Упал блок на голову (обрушение) — 25.
##   Падение с высоты больше 5 тайлов — по 10 за каждый тайл сверх 5 (не больше 60).
##   Упал за край уровня — 30 (и, как раньше, появляется у флажка).
## После удара полсекунды «неуязвимости» (цепочка бочек не «съедает» героя за миг).
## Запасная каска («h») спасает от одного удара целиком: каска слетает, мораль цела.
## Если 4 с ничего не случалось, мораль понемногу восстанавливается (4 в секунду).
## Новый флажок-чекпоинт восстанавливает мораль героя, который его поднял, до 100.
##
## На нуле герой «увольняется по собственному желанию»: играет одна из анимаций
## «увольнения» (реестр data/firing.json, случайная, но не та же, что в прошлый раз),
## и через 3 с после увольнения он «принимается на работу заново» у последнего
## поднятого флажка (RoomFlow.respawn_point) — вылезает из папки и ловит каску.
## Разрушения, постройки, запас и штрафы при этом сохраняются; за увольнение
## выписывается штраф (только для рейтинга комнаты).
class_name Morale
extends Node

signal changed(hero: Player, value: float)
signal hurt(hero: Player, amount: float, cause: String)
## Удар принял на себя запасная каска.
signal shielded(hero: Player, cause: String)
signal fired(hero: Player, variant: String)
signal rehired(hero: Player)

const MAX := 100.0
const BLAST_MIN := 15.0
const BLAST_MAX := 60.0
const BONK := 25.0
const FALL_OUT := 30.0
const FALL_SAFE_TILES := 5.0
const FALL_PER_TILE := 10.0
const FALL_MAX := 60.0
const INVULN := 0.5
const REHIRE_INVULN := 1.5
const REGEN_AFTER := 4.0
const REGEN_RATE := 4.0
## Через сколько секунд после увольнения герой снова в строю.
const RESPAWN_TIME := 3.0
const REGISTRY := "res://data/firing.json"

## Прошлый вариант «увольнения» (общий для обоих героев и переживает смену комнаты).
static var last_variant := ""

var heroes: Array[Player] = []
var party: Party
var explosions: ExplosionSystem
## Куда «принять на работу» героя с индексом i (Main отдаёт RoomFlow.respawn_point).
var respawn_fn: Callable
## Выключено — урона нет (герои уходят в выход, показывается отчёт).
var enabled := true
## Варианты «увольнения» и «приём на работу» из реестра.
var variants: Array = []
var rehire_info := {"id": "folder", "time": 0.7}
## Сколько раз за комнату увольняли (для отчёта и тестов).
var fired_count := 0

var _value := {}
var _st := {}
var _sfx: SfxBank

func _ready() -> void:
	load_registry(REGISTRY)

func load_registry(path: String) -> void:
	variants = []
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			variants = d.get("variants", [])
			rehire_info = d.get("rehire", rehire_info)
	if variants.is_empty():
		push_warning("Нет вариантов «увольнения» в %s" % path)
		variants = [{"id": "stamp", "time": 1.6}]

func setup(hero_list: Array[Player], p: Party, ex: ExplosionSystem, stab: StabilitySystem) -> void:
	heroes = hero_list
	party = p
	explosions = ex
	_sfx = SfxBank.new().setup(["thud", "boing", "ding", "whoosh", "squeak", "slide", "pop", "creak"], -5.0)
	add_child(_sfx)
	for h in heroes:
		_value[h] = MAX
		_st[h] = {"inv": 0.0, "calm": REGEN_AFTER, "dead": false, "dead_t": 0.0,
			"top": h.global_position.y, "last": h.global_position}
		h.landed.connect(func(): _on_landed(h))
	if ex != null:
		ex.exploded.connect(_on_explosion)
	if stab != null:
		stab.hero_hit.connect(_on_hero_hit)
	if party != null:
		party.fell_out.connect(func(h): damage(h, FALL_OUT, "fall_out", true))

func value(h: Player) -> float:
	return _value.get(h, MAX)

func is_fired(h: Player) -> bool:
	return _st.has(h) and _st[h].dead

## Сколько секунд осталось до «приёма на работу» (0 — герой в строю).
func respawn_left(h: Player) -> float:
	if not is_fired(h):
		return 0.0
	return maxf(RESPAWN_TIME - _st[h].dead_t, 0.0)

## Восстановить мораль (флажок-чекпоинт).
func restore(h: Player) -> void:
	if not _value.has(h) or is_fired(h):
		return
	if _value[h] < MAX:
		_value[h] = MAX
		changed.emit(h, MAX)

## Снизить мораль героя. ignore_inv — удар засчитывается даже во время неуязвимости.
## Возвращает, сколько отняли на самом деле.
func damage(h: Player, amount: float, cause: String, ignore_inv: bool = false) -> float:
	if not enabled or not _st.has(h) or amount <= 0.0:
		return 0.0
	var s: Dictionary = _st[h]
	if s.dead or (s.inv > 0.0 and not ignore_inv):
		return 0.0
	s.inv = INVULN
	s.calm = 0.0
	# Запасная каска принимает удар на себя (раздел 7E).
	var acts = h.get_node_or_null("Acts")
	if acts != null:
		if acts.helmet_just_lost() or acts.lose_helmet():
			shielded.emit(h, cause)
			return 0.0
	var before: float = _value[h]
	_value[h] = maxf(before - amount, 0.0)
	_flash(h)
	hurt.emit(h, before - _value[h], cause)
	changed.emit(h, _value[h])
	if _value[h] <= 0.0:
		fire_hero(h)
	return before - _value[h]

## Выбрать вариант «увольнения»: случайный, но не как в прошлый раз.
func pick_variant() -> Dictionary:
	var options := variants.filter(func(v): return v.get("id", "") != last_variant)
	if options.is_empty():
		options = variants
	var v: Dictionary = options[randi() % options.size()]
	last_variant = v.get("id", "")
	return v

## «Уволить» героя (мораль на нуле; F5 — уволить активного, чтобы посмотреть анимации).
func fire_hero(h: Player, variant_id: String = "") -> void:
	if not _st.has(h) or _st[h].dead:
		return
	var v := {}
	if variant_id != "":
		for x in variants:
			if x.get("id", "") == variant_id:
				v = x
		last_variant = variant_id
	if v.is_empty():
		v = pick_variant()
	var s: Dictionary = _st[h]
	s.dead = true
	s.dead_t = 0.0
	_value[h] = 0.0
	fired_count += 1
	h.fired = true
	h.frozen = true
	h.climbing = false
	h.velocity = Vector2.ZERO
	_set_body(h, false)
	var acts = h.get_node_or_null("Acts")
	if acts != null:
		acts.stop()
	FiringFx.spawn(h, v, false, _sfx)
	changed.emit(h, 0.0)
	fired.emit(h, String(v.get("id", "")))

func _rehire(h: Player) -> void:
	var s: Dictionary = _st[h]
	var i := heroes.find(h)
	var to: Vector2 = h.global_position
	if respawn_fn.is_valid():
		to = respawn_fn.call(i)
	Poof.spawn(h.get_parent(), h.global_position)
	h.teleport(to)
	h.fired = false
	h.frozen = false
	_set_body(h, true)
	s.dead = false
	s.inv = REHIRE_INVULN
	s.calm = 0.0
	s.top = to.y
	s.last = to
	_value[h] = MAX
	FiringFx.spawn(h, rehire_info, true, _sfx)
	if party != null:
		party.hero_respawned(h)
	changed.emit(h, MAX)
	rehired.emit(h)

## Спрятать/показать героя: значок над головой, лишние каски и столкновения.
func _set_body(h: Player, on: bool) -> void:
	var col := h.get_node_or_null("Collision")
	if col != null:
		col.set_deferred("disabled", not on)
	for n in ["Badge", "Acts"]:
		var node := h.get_node_or_null(n)
		if node != null:
			node.visible = on
	if h.visual != null:
		h.visual.visible = true
		if on:
			h.visual.position = Vector2.ZERO
			h.visual.rotation = 0.0
			h.visual.scale = Vector2.ONE
			h.visual.modulate = Color.WHITE

## Герой мигает красным, когда мораль падает.
func _flash(h: Player) -> void:
	if h.visual == null:
		return
	var tw := h.create_tween()
	h.visual.modulate = Color(1.0, 0.45, 0.45)
	tw.tween_property(h.visual, "modulate", Color.WHITE, 0.35)

# --- Кадр ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var s: Dictionary = _st[h]
		if s.dead:
			s.dead_t += delta
			if s.dead_t >= RESPAWN_TIME:
				_rehire(h)
			continue
		s.inv = maxf(s.inv - delta, 0.0)
		s.calm += delta
		if s.calm >= REGEN_AFTER and _value[h] < MAX:
			_value[h] = minf(_value[h] + REGEN_RATE * delta, MAX)
			changed.emit(h, _value[h])
		# Высота падения: верхняя точка в воздухе. Телепорт (резкий скачок) —
		# не падение, отсчёт начинается заново.
		var p := h.global_position
		if p.distance_to(s.last) > 40.0 or h.is_on_floor() or h.climbing or h.frozen:
			s.top = p.y
		else:
			s.top = minf(s.top, p.y)
		s.last = p

func _on_hero_hit(h: Node) -> void:
	if h is Player:
		damage(h, BONK, "bonk")

func _on_landed(h: Player) -> void:
	var s: Dictionary = _st[h]
	var height: float = (h.global_position.y - s.top) / Palette.TILE
	s.top = h.global_position.y
	if height > FALL_SAFE_TILES:
		damage(h, minf((height - FALL_SAFE_TILES) * FALL_PER_TILE, FALL_MAX), "fall")

func _on_explosion(at: Vector2, radius: float) -> void:
	var reach := radius * (explosions.push_reach if explosions != null else 1.7)
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var dist := (h.global_position + Vector2(0, -27)).distance_to(at)
		if dist > reach:
			continue
		var k := 1.0 - dist / reach
		var scale := explosions.hurt_scale if explosions != null else 1.0
		damage(h, lerpf(BLAST_MIN, BLAST_MAX, k) * scale, "blast")
