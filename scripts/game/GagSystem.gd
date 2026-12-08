## Этап 6в. Матрица гэгов (docs/GDD.md, раздел 7, J6): «объект A × событие B → реакция».
## Все гэги лежат в data/gags.json; новая запись там добавляет гэг без правок кода,
## если пользуется уже известными событиями, объектами и реакциями (они перечислены
## ниже и проверяются функцией validate). Формат записи:
##   {"id": "уникальное_имя", "a": кто реагирует, "b": на какое событие,
##    "near": не дальше стольких пикселей от события (необязательно),
##    "if": {"material": "dirt", "count_min": 2, "actor": "bahlan", "solo": true} (необязательно),
##    "chance": 0..1, "cooldown": секунды, "pool": "имя" (варианты, выбираются случайно без повтора подряд),
##    "big": true (крупный гэг: пока он идёт, другие крупные не начинаются),
##    "always": true (механика, а не шутка: срабатывает, даже если герой занят),
##    "interrupt": true (важный гэг: может перебить текущую реакцию героя),
##    "also": true (этап 14: реакция второго героя — играет, даже если на это событие
##                  уже отреагировал другой герой; для неактивного напарника),
##    "do": [{"t": задержка, "who": "subject" | "actor" | "other",
##            "emote" | "pose" | "act" | "helmet" | "react" | "fx" | "sound": ...}, ...]}
## Правила, чтобы гэги не накладывались:
##   - за одно событие реагирует не больше одного героя (первая подходящая запись в файле);
##   - герой, который уже играет позу-реакцию, новую не начинает; между реакциями
##     одного героя пауза settings.hero_gap;
##   - у каждой записи своя перезарядка (cooldown);
##   - крупные гэги (big) не идут одновременно.
## Плотность: если settings.quiet_after секунд не было ни одного гэга, случается
## событие «quiet» (тишина) — на него реагируют мышь в каске, крот, лампа, паучок.
class_name GagSystem
extends Node2D

## Сыгран гэг: id записи и кто реагировал (имя героя или вид предмета).
signal gag_played(id: String, subject: String)

## События, на которые можно реагировать (поле "b").
const EVENTS := {
	"explosion": "взрыв (actor — кто бросил шашку)",
	"chain": "цепочка взрывов (count — сколько подряд)",
	"fuse": "герой поджёг и бросил шашку",
	"pick": "удар киркой (material: dirt, wood, stone, bedrock, mechanism)",
	"shaking": "потолок затрясся (count — сколько блоков)",
	"crash": "рухнувший блок упал (material)",
	"bonk": "что-то упало герою на голову (by: block, sign)",
	"knocked": "героя отбросило взрывом",
	"hard_landing": "герой упал с высоты (height_tiles)",
	"built": "построено (kind: prop, bridge, ladder, fragile)",
	"overload": "крепь перегружена, скрипит",
	"support_broken": "постройка сломалась (kind)",
	"pickup": "подобран ресурс (kind: wood, stone)",
	"coin": "подобрана монета",
	"fine": "штраф (reason)",
	"crate": "аварийный ящик выдал запас",
	"rope": "верёвка вытащила героя из ямы",
	"rescued": "герой вытащил застрявшего напарника (actor — спаситель)",
	"teleport": "напарник телепортировался к игроку",
	"switch": "игрок сменил героя (actor — новый)",
	"band": "резинка тянет убегающего",
	"quiet": "тишина: давно ничего смешного",
	"touch": "герой коснулся предмета (prop — вид)",
	"under": "герой встал под табличкой",
	"lit": "загорелась бочка, ящик или газ (kind: barrel, crate, gas; actor — кто поджёг)",
	"scared": "бочка испугалась огня и отпрыгнула",
	"chain_bonus": "цепочка от 5 звеньев: конфетти и фанфары (count)",
	"fired": "героя «уволили» — мораль на нуле (actor — уволенный, variant)",
	"rehired": "героя «приняли на работу» у флажка (actor)",
	"wall_gone": "этап 10: стену, на которую показывал знак «выход», сломали",
	"lever_hit": "этап 10: герой ударил киркой по рычагу «не вскрывать» (actor)",
	"secret": "этап 10: герой нашёл секрет (actor)",
	"foreman_fine": "этап 11: крот-прораб сунул бланк герою в лицо (actor — оштрафованный, pages — листов)",
	"abacus_broken": "этап 11: у аудитора сломались счёты (actor — ближайший герой)",
	"auditor_bonk": "этап 11: аудитор упал герою на голову (actor)",
	"enemy_blasted": "этап 11: взрыв попал по врагу (actor — кто взорвал, enemy: foreman, auditor; cancelled — штраф отменён)",
	"form_ok": "этап 12: «Форма 27-Б» принята — штамп в зелёной зоне (actor — подавший)",
	"form_fail": "этап 12: «Форма 27-Б» не принята (actor — подавший, variant: burn, plane)",
	"gear_found": "этап 12: герой подобрал шестерёнку для лебёдки (actor)",
	"repaired": "этап 12: Гвоздев починил лебёдку лифта (actor)",
	"lift_ride": "этап 12: лифт тронулся (actor — активный герой; mode: approved — сначала «не туда», blown — тормоз взорван, call)",
	"spores": "этап 12б: гроздь спор хлопнула от тепла (actor — кто поджёг, иначе ближайший)",
	"water": "этап 12б: из водяного кармана полилась вода (actor — кто сломал, иначе ближайший)",
	"mushroom": "этап 12б: грибница намокла — растёт грибной мост (actor — ближайший)",
	"fuse_cut": "этап 12б: герой перерубил бикфордов шнур киркой (actor)",
	"plunger": "этап 12б: герой нажал взрывную машинку (actor)",
	"cave_in": "этап 12б: потолок туннеля загудел — сейчас пойдёт обвал (actor — ближайший)",
	"cave_in_held": "этап 12б: крепь удержала обвал над собой (actor — ближайший)",
	"remodel": "этап 12в: сломана перегородка — штраф «перепланировка» (actor — ближайший)",
	"door_smack": "этап 12в: дверь кабинета распахнулась и стукнула героя по лбу (actor — ушибленный)",
	"chair_bowl": "этап 12в: кресло на колёсиках сбило героя, как кеглю (actor — сбитый)",
	"chair_broken": "этап 12в: взрыв разнёс кресло — штраф за имущество (actor — ближайший)",
	"throne": "этап 12в: герой посидел на троне начальника — смыв и фонтан (actor)",
	"trap_kit": "этап 12в: Гвоздев подобрал заготовку капкана (actor)",
	"trap_set": "этап 12в: Гвоздев поставил капкан (actor)",
	"trap_caught": "этап 12в: капкан поймал прораба или босса (actor — ближайший)",
	"trap_whack": "этап 12в: Бахлан стукнул пойманного прораба киркой (actor)",
	"boss_roar": "этап 13: босс Крот-Прораб рычит — бой начался или новая фаза (actor — ближайший)",
	"boss_form": "этап 13: бланк босса «оформить акт» попал в героя (actor)",
	"boss_ram": "этап 13: босс сбил героя тараном (actor)",
	"boss_wall": "этап 13: босс врезался в стену и трясёт головой (actor — ближайший)",
	"boss_hit": "этап 13: попадание по боссу (actor — кто ударил, иначе ближайший)",
	"boss_defeated": "этап 13: босс побеждён (actor — ближайший)",
	"boosted": "этап 14: взрыв подбросил героя на платформу выше (actor — подброшенный, height_tiles)",
	"lift_stuck": "этап 14: лифт «на согласовании» застрял между этажами, играет музыка (actor — активный герой)",
	"lift_drop": "этап 14: застрявший лифт ухнул вниз и поехал дальше (actor — активный герой)",
	"barrel_race": "этап 14: две бочки горят разом — кто взорвётся первой (actor — кто поджёг вторую)",
	"index_max": "этап 15: «Индекс Обрушения» на максимуме — внеплановое обрушение (actor — активный герой)",
}
## Кто реагирует (поле "a"), кроме видов предметов из Props.REACTIONS.
const HERO_SUBJECTS := ["actor", "other", "companion", "bahlan", "gvozdev", "hero", "spot"]
const STEP_KEYS := ["t", "who", "emote", "pose", "act", "helmet", "react", "fx", "sound"]

@export_file("*.json") var data_path := "res://data/gags.json"

var settings := {"quiet_after": 7.0, "hero_gap": 1.0, "idle_after": 3.0, "idle_gap": [3.5, 5.5], "chain_window": 0.7}
var gags: Array = []
var idle_sets := {}
## Сыгранные гэги: [{id, subject, time}] (для автотестов и отладки).
var history: Array = []
## Сколько секунд не было ни одного гэга.
var since_gag := 0.0

var level: LevelLoader
var heroes: Array = []
var party: Party
var props: Props

var _time := 0.0
var _cooldown := {}
var _pool_last := {}
var _hero_free := {}
var _big_until := 0.0
var _pending: Array = []
var _booms: Array = []
var _air := {}
var _sfx: SfxBank
var _last_by: Node = null
## Этап 14: откуда героя отбросило взрывом (id героя → y ног), для события boosted.
var _knock_from := {}

func _ready() -> void:
	load_data(data_path)

## Загрузить гэги из файла (можно вызвать ещё раз с другим файлом).
func load_data(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("Нет файла гэгов: %s" % path)
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		push_warning("Файл гэгов не читается: %s" % path)
		return false
	settings.merge(d.get("settings", {}), true)
	idle_sets = d.get("idle", {})
	gags = d.get("gags", [])
	for err in validate():
		push_warning("gags.json: " + err)
	var names := []
	for g in gags:
		for s in g.get("do", []):
			if s.has("sound") and not names.has(s.sound):
				names.append(s.sound)
	if _sfx != null:
		_sfx.queue_free()
	_sfx = SfxBank.new().setup(names, -9.0)
	add_child(_sfx)
	return true

func setup(lvl: LevelLoader, hero_list: Array, p: Party, prp: Props, sys: Dictionary) -> void:
	level = lvl
	heroes = hero_list
	party = p
	props = prp
	var gap: Array = settings.idle_gap
	for h in heroes:
		var acts: HeroActs = h.get_node_or_null("Acts")
		if acts == null:
			acts = HeroActs.new()
			acts.name = "Acts"
			h.add_child(acts)
		acts.setup(h, idle_sets.get(String(h.name).to_lower(), []), float(settings.idle_after), Vector2(gap[0], gap[1]))
		acts.act_started.connect(func(_a, _idle): since_gag = 0.0)
		h.knocked.connect(func(_v):
			if not _knock_from.has(h.get_instance_id()):
				_knock_from[h.get_instance_id()] = {"y": h.global_position.y, "t": _time}
			fire("knocked", h.global_position, h))
		h.landed.connect(func(): _on_landed(h))
		if h is Miner:
			h.dynamite_thrown.connect(func(_s): fire("fuse", h.global_position, h))
			h.pickaxe_hit.connect(func(c, hit):
				if hit:
					fire("pick", level.cell_center(c), h, {"material": h.last_hit_type}))
	if props != null:
		props.touched.connect(func(ev, item, h): fire(ev, item.pos, h, {"item": item, "prop": item.kind, "by": item.kind}))
	if party != null:
		party.companion_teleported.connect(func(h): fire("teleport", h.global_position, h))
		party.active_changed.connect(func(h): fire("switch", h.global_position, h))
		party.band_stretched.connect(func(h): fire("band", h.global_position, h))
	var ex: ExplosionSystem = sys.get("explosions")
	if ex != null:
		ex.blasted.connect(_on_blast)
	var st: StabilitySystem = sys.get("stability")
	if st != null:
		st.shaking_started.connect(func(cells): fire("shaking", _center(cells), null, {"count": cells.size()}))
		st.landed.connect(func(cell, t): fire("crash", level.cell_center(cell), null, {"material": t}))
		st.hero_hit.connect(func(h): fire("bonk", h.global_position, h, {"by": "block"}))
		st.prop_overloaded.connect(func(pr): fire("overload", _center(pr.cells), null))
	var sup: Supports = sys.get("supports")
	if sup != null:
		sup.built.connect(func(kind, cells):
			var at := _center(cells)
			fire("built", at, nearest_hero(at), {"kind": kind}))
		sup.broken.connect(func(kind, cells): fire("support_broken", _center(cells), null, {"kind": kind}))
	var dr: ResourceDrops = sys.get("drops")
	if dr != null:
		dr.collected.connect(func(kind, h): fire("pickup", h.global_position, h, {"kind": kind}))
	var bud: Budget = sys.get("budget")
	if bud != null:
		bud.coin_taken.connect(func(h, at): fire("coin", at, h))
		bud.fined.connect(func(reason, _amount, _total):
			var a := _active()
			fire("fine", a.global_position if a else Vector2.ZERO, a, {"reason": reason}))
	var cr: SupplyCrates = sys.get("crates")
	if cr != null:
		cr.refilled.connect(func(i, _added):
			var at: Vector2 = cr.crates[i].pos
			fire("crate", at, nearest_hero(at)))
	var exs: Explosives = sys.get("explosives")
	if exs != null:
		exs.lit.connect(func(kind, at, by): fire("lit", at, by, {"kind": kind}))
		exs.scared.connect(func(at): fire("scared", at, null))
		exs.race.connect(func(at, by): fire("barrel_race", at, by))
	var chf: ChainReaction = sys.get("chain")
	if chf != null:
		# Автор цепочки — тот, кто устроил последний взрыв (шашку бросил или бочку поджёг).
		chf.bonus.connect(func(count, at):
			fire("chain_bonus", at, _last_by if is_instance_valid(_last_by) else null, {"count": count}))
	var rs: Rescue = sys.get("rescue")
	if rs != null:
		rs.rope_finished.connect(func(h): fire("rope", h.global_position, h))
		rs.pulled_out.connect(func(h, by): fire("rescued", h.global_position, by))

## Этап 9: «увольнение» и «приём на работу» (Morale) — тоже события для гэгов.
func watch_morale(m: Morale) -> void:
	m.fired.connect(func(h, v): fire("fired", h.global_position, h, {"variant": v}))
	m.rehired.connect(func(h): fire("rehired", h.global_position, h))

# --- Кадр --------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time += delta
	since_gag += delta
	# Высота падения: запоминаем самую верхнюю точку в воздухе.
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var k: int = h.get_instance_id()
		if h.is_on_floor() or h.climbing or h.frozen:
			if h.climbing or h.frozen:
				_air.erase(k)
				_knock_from.erase(k)
		else:
			_air[k] = minf(_air.get(k, h.global_position.y), h.global_position.y)
	# Отложенные шаги гэгов.
	if not _pending.is_empty():
		var keep: Array = []
		for p in _pending:
			if p.at <= _time:
				_run_step(p.step, p.ctx)
			else:
				keep.append(p)
		_pending = keep
	if since_gag >= float(settings.quiet_after):
		since_gag = 0.0
		var a := _active()
		if a != null:
			fire("quiet", a.global_position + Vector2(0, -30), a)

func _on_landed(h: Player) -> void:
	var k: int = h.get_instance_id()
	# Этап 14 (GDD 7K-1): взрыв «подкинул» героя на платформу выше.
	if _knock_from.has(k):
		var from: Dictionary = _knock_from[k]
		var up: float = (float(from.y) - h.global_position.y) / Palette.TILE
		_knock_from.erase(k)
		if up >= 1.5 and _time - float(from.t) <= 4.0:
			fire("boosted", h.global_position, h, {"height_tiles": up})
	if not _air.has(k):
		return
	var height: float = (h.global_position.y - _air[k]) / Palette.TILE
	_air.erase(k)
	if height >= 4.0:
		fire("hard_landing", h.global_position, h, {"height_tiles": height})

func _on_blast(at: Vector2, radius: float, by: Node) -> void:
	_last_by = by if by is Player else null
	fire("explosion", at, by, {"radius": radius})
	_booms = _booms.filter(func(t): return _time - t <= float(settings.chain_window))
	_booms.append(_time)
	if _booms.size() >= 2:
		fire("chain", at, by, {"count": _booms.size()})

# --- Главное: событие → реакции ------------------------------------------------

## Случилось событие. Возвращает, сколько гэгов сыграно.
func fire(event: String, at: Vector2, actor: Node = null, data: Dictionary = {}) -> int:
	var played := 0
	var hero_done := false
	var used := {}
	var pools_done := {}
	var ctx_base := {"event": event, "at": at, "actor": actor, "data": data}
	if actor != null:
		data = data.duplicate()
		data["actor"] = String(actor.name).to_lower()
	for entry in gags:
		if entry.get("b", "") != event:
			continue
		var g: Dictionary = entry
		var pool: String = g.get("pool", "")
		if pool != "":
			if pools_done.has(pool):
				continue
			pools_done[pool] = true
			g = _pick_from_pool(pool, event, at, actor, data)
			if g.is_empty():
				continue
		elif not _ready_to_play(g, at, actor, data):
			continue
		var is_hero: bool = HERO_SUBJECTS.has(g.a) and g.a != "spot"
		var always: bool = g.get("always", false)
		if is_hero and hero_done and not always and not g.get("also", false):
			continue
		var subjects := _subjects(g, at, actor, data)
		var any := false
		for s in subjects:
			var key: String = _key(s)
			if used.has(key) and not always:
				continue
			if s is Player and not always and not (g.get("interrupt", false) or _hero_ready(s)):
				continue
			if g.has("chance") and randf() > float(g.chance):
				continue
			var ctx := ctx_base.duplicate()
			ctx["subject"] = s
			ctx["actor"] = actor
			ctx["always"] = always or g.get("interrupt", false)
			if not _apply(g, ctx):
				continue
			used[key] = true
			any = true
			if s is Player and not always:
				hero_done = true
				_hero_free[s.get_instance_id()] = _time + float(settings.hero_gap) + _length(g)
			var who: String = String(s.name).to_lower() if s is Node else (s.kind if s is Dictionary else "spot")
			history.append({"id": g.id, "subject": who, "time": _time, "event": event})
			gag_played.emit(g.id, who)
		if any:
			played += 1
			_cooldown[g.id] = _time + float(g.get("cooldown", 0.0))
			if g.get("big", false):
				_big_until = _time + _length(g) + 0.5
			if not always:
				since_gag = 0.0
	return played

func _ready_to_play(g: Dictionary, at: Vector2, actor: Node, data: Dictionary) -> bool:
	if _cooldown.get(g.id, -1.0) > _time:
		return false
	if g.get("big", false) and _big_until > _time:
		return false
	return _match_if(g.get("if", {}), data, actor)

## Варианты одного «пула» — случайно, без повтора подряд.
func _pick_from_pool(pool: String, event: String, at: Vector2, actor: Node, data: Dictionary) -> Dictionary:
	var options: Array = []
	for g in gags:
		if g.get("pool", "") == pool and g.get("b", "") == event and _ready_to_play(g, at, actor, data) \
				and _has_subject(g, at, actor, data):
			options.append(g)
	if options.is_empty():
		return {}
	if options.size() > 1:
		options = options.filter(func(g): return g.id != _pool_last.get(pool, ""))
	var g: Dictionary = options[randi() % options.size()]
	_pool_last[pool] = g.id
	return g

## Есть ли сейчас кому сыграть этот гэг (чтобы вариант из пула не «пропал»).
func _has_subject(g: Dictionary, at: Vector2, actor: Node, data: Dictionary) -> bool:
	for s in _subjects(g, at, actor, data):
		if s is Player and not (g.get("interrupt", false) or _hero_ready(s)):
			continue
		if s is Dictionary:
			for st in g.get("do", []):
				if st.has("react") and props.can_react(s, st.react):
					return true
			continue
		return true
	return false

func _key(s) -> String:
	if s is Node:
		return "n%d" % s.get_instance_id()
	if s is Dictionary and props != null:
		return "p%d" % props.items.find(s)
	return "spot"

func _match_if(cond: Dictionary, data: Dictionary, actor: Node) -> bool:
	for k in cond:
		var want = cond[k]
		if k == "solo":
			if party != null and party.is_coop() == bool(want):
				return false
		elif k.ends_with("_min"):
			if float(data.get(k.trim_suffix("_min"), -INF)) < float(want):
				return false
		elif k.ends_with("_max"):
			if float(data.get(k.trim_suffix("_max"), INF)) > float(want):
				return false
		elif want is Array:
			if not want.has(data.get(k)):
				return false
		elif data.get(k) != want:
			return false
	return true

func _hero_ready(h: Player) -> bool:
	var acts: HeroActs = h.get_node_or_null("Acts")
	if acts != null and acts.busy():
		return false
	return _hero_free.get(h.get_instance_id(), -1.0) <= _time

## Длительность гэга: самая поздняя поза плюс её задержка.
func _length(g: Dictionary) -> float:
	var n := 0.0
	for s in g.get("do", []):
		var l := float(HeroActs.POSES.get(s.get("pose", ""), HeroActs.IDLES.get(s.get("act", ""), 0.6)))
		n = maxf(n, float(s.get("t", 0.0)) + l)
	return n

## Кто реагирует: герои, предметы или точка события.
func _subjects(g: Dictionary, at: Vector2, actor: Node, data: Dictionary) -> Array:
	var a: String = g.a
	var near := float(g.get("near", 0.0))
	var out: Array = []
	match a:
		"spot":
			return ["spot"]
		"actor":
			if actor is Player:
				out.append(actor)
		"other":
			if actor is Player:
				for h in heroes:
					if h != actor:
						out.append(h)
			elif party != null and not party.is_coop():
				out.append(party.companion())
			else:
				var h := nearest_hero(at)
				if h != null:
					out.append(h)
		"companion":
			if party != null and not party.is_coop():
				out.append(party.companion())
		"bahlan", "gvozdev":
			for h in heroes:
				if String(h.name).to_lower() == a:
					out.append(h)
		"hero":
			var h := nearest_hero(at)
			if h != null:
				out.append(h)
		_:
			if props == null:
				return []
			if data.has("item"):
				if data.item.kind == a:
					out.append(data.item)
				return out
			return props.in_radius(a, at, near if near > 0.0 else 1.0e9)
	if near > 0.0:
		out = out.filter(func(h): return is_instance_valid(h) and (h.global_position + Vector2(0, -30)).distance_to(at) <= near)
	return out

func _apply(g: Dictionary, ctx: Dictionary) -> bool:
	# Предмет сначала проверяем: умеет ли он эту реакцию прямо сейчас (лампа уже разбита и т. п.).
	var s = ctx.subject
	if s is Dictionary:
		var can := false
		for st in g.get("do", []):
			if st.has("react") and st.get("who", "subject") == "subject":
				can = can or props.can_react(s, st.react)
		if not can:
			return false
	for st in g.get("do", []):
		var t := float(st.get("t", 0.0))
		if t > 0.0:
			_pending.append({"at": _time + t, "step": st, "ctx": ctx})
		else:
			_run_step(st, ctx)
	return true

func _run_step(st: Dictionary, ctx: Dictionary) -> void:
	var target = ctx.subject
	match st.get("who", "subject"):
		"actor":
			target = ctx.actor
		"other":
			target = null
			for h in heroes:
				if h != ctx.actor:
					target = h
	var at: Vector2 = ctx.at
	if st.has("sound"):
		_sfx.play(st.sound, randf_range(0.92, 1.08))
	if target is Player and is_instance_valid(target):
		var h: Player = target
		var acts: HeroActs = h.get_node_or_null("Acts")
		var dir := int(signf(at.x - h.global_position.x))
		if acts != null:
			if st.has("emote"):
				acts.show_emote(st.emote, float(st.get("seconds", 1.2)))
			if st.has("pose"):
				acts.play_pose(st.pose, dir, ctx.get("always", false) or float(st.get("t", 0.0)) > 0.0)
			if st.has("act"):
				var act: String = st.act
				if act == "random" and not acts.idle_list.is_empty():
					act = acts.idle_list[randi() % acts.idle_list.size()]
				acts.play_idle(act)
			if st.has("helmet"):
				if st.helmet == "add":
					acts.add_helmet()
				else:
					acts.lose_helmet()
		if st.has("fx"):
			GagFx.spawn(get_parent(), st.fx, h.global_position + Vector2(0, -30), -dir, level)
	elif target is Dictionary:
		var it: Dictionary = target
		if st.has("react"):
			props.react(it, st.react, signf(it.pos.x - at.x), at)
		if st.has("fx"):
			GagFx.spawn(get_parent(), st.fx, it.pos, signf(it.pos.x - at.x), level)
	elif st.has("fx"):
		var d := 1.0
		if ctx.actor is Node2D:
			d = signf(at.x - ctx.actor.global_position.x)
		elif randf() < 0.5:
			d = -1.0
		GagFx.spawn(get_parent(), st.fx, at, d, level)

# --- Помощники -----------------------------------------------------------------

func _active() -> Player:
	if party != null:
		return party.active_hero()
	return heroes[0] if not heroes.is_empty() else null

func nearest_hero(at: Vector2) -> Player:
	var best: Player = null
	var bd := INF
	for h in heroes:
		if is_instance_valid(h):
			var d: float = h.global_position.distance_to(at)
			if d < bd:
				bd = d
				best = h
	return best

func _center(cells: Array) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for c in cells:
		sum += level.cell_center(c)
	return sum / cells.size()

## Сколько раз сыгран гэг с таким id.
func played_count(id: String) -> int:
	return history.filter(func(h): return h.id == id).size()

## Проверка данных: неизвестные события, объекты и реакции. Пустой список — всё хорошо.
func validate() -> Array[String]:
	var errs: Array[String] = []
	var ids := {}
	for g in gags:
		var id: String = g.get("id", "")
		if id == "":
			errs.append("запись без id: %s" % g)
			continue
		if ids.has(id):
			errs.append("%s: id повторяется" % id)
		ids[id] = true
		if not EVENTS.has(g.get("b", "")):
			errs.append("%s: неизвестное событие «%s»" % [id, g.get("b", "")])
		var a: String = g.get("a", "")
		var is_prop := Props.REACTIONS.has(a)
		if not is_prop and not HERO_SUBJECTS.has(a):
			errs.append("%s: неизвестно, кто реагирует: «%s»" % [id, a])
		if (g.get("do", []) as Array).is_empty():
			errs.append("%s: нет реакций (do)" % id)
		for st in g.get("do", []):
			for k in st:
				if not STEP_KEYS.has(k) and k != "seconds":
					errs.append("%s: неизвестный ключ «%s»" % [id, k])
			if st.has("emote") and not HeroActs.EMOTES.has(st.emote):
				errs.append("%s: неизвестная эмоция «%s»" % [id, st.emote])
			if st.has("pose") and not HeroActs.POSES.has(st.pose):
				errs.append("%s: неизвестная поза «%s»" % [id, st.pose])
			if st.has("act") and st.act != "random" and not HeroActs.IDLES.has(st.act):
				errs.append("%s: неизвестная сценка «%s»" % [id, st.act])
			if st.has("helmet") and not ["add", "lose"].has(st.helmet):
				errs.append("%s: каска — только add или lose" % id)
			if st.has("fx") and not GagFx.KINDS.has(st.fx):
				errs.append("%s: неизвестный эффект «%s»" % [id, st.fx])
			if st.has("sound") and not Synth.NAMES.has(st.sound):
				errs.append("%s: неизвестный звук «%s»" % [id, st.sound])
			if st.has("react"):
				if not is_prop or st.get("who", "subject") != "subject":
					errs.append("%s: react — только для предметов" % id)
				elif not Props.REACTIONS[a].has(st.react):
					errs.append("%s: %s не умеет «%s»" % [id, a, st.react])
	for hero_id in idle_sets:
		for act in idle_sets[hero_id]:
			if not HeroActs.IDLES.has(act):
				errs.append("idle %s: неизвестная сценка «%s»" % [hero_id, act])
	return errs
