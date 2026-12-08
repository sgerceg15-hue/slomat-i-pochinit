## Этап 12б. «Звено цепочки» для объекта, логика которого живёт вне узлов Godot
## (например, гроздь спор из scripts/logic/SporeLogic.gd). ExplosionSystem поджигает
## соседей через группу "chainable" и ждёт от звена: can_chain(), is_lit(),
## ignite_soon(delay, cid), chain_id, chain_margin, owner_hero. Прокси отвечает
## на эти вопросы, спрашивая логику через функции-ссылки, и сам ничего не рисует.
class_name ChainProxy
extends Node2D

## Номер цепочки, в которой загорелось звено (ExplosionSystem считает звенья по нему).
var chain_id := 0
## Насколько дальше радиуса взрыва звено ещё загорается (пиксели).
var chain_margin := 0.0
## Кто поджёг (для штрафов и гэгов).
var owner_hero: Node = null
var can_chain_fn: Callable
var is_lit_fn: Callable
var ignite_fn: Callable

static func create(at: Vector2, margin: float, can_chain: Callable, is_lit: Callable, ignite: Callable) -> ChainProxy:
	var p := ChainProxy.new()
	p.position = at
	p.chain_margin = margin
	p.can_chain_fn = can_chain
	p.is_lit_fn = is_lit
	p.ignite_fn = ignite
	p.add_to_group("chainable")
	return p

func can_chain() -> bool:
	return can_chain_fn.call()

func is_lit() -> bool:
	return is_lit_fn.call()

func ignite_soon(delay: float = ExplosionSystem.CHAIN_DELAY, cid: int = 0) -> void:
	if not can_chain():
		return
	if cid != 0:
		chain_id = cid
	ignite_fn.call(delay)

## Звено отработало и снова «целое» (гроздь выросла заново): забыть старую цепочку.
func reset() -> void:
	chain_id = 0
	owner_hero = null
