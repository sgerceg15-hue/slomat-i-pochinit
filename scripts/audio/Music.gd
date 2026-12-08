## Этап 16. Адаптер «лифтовой» музыки: ноты решает scripts/logic/MusicLogic.gd
## (данные — data/music.json), здесь — только звук. Инструменты синтезируются
## один раз (Synth.lift_key — «электропиано», Synth.lift_bass — мягкий бас, обе ноты
## «до»); нужная высота — pitch_scale плеера, фальшь — сдвиг на центы и «плавание»
## плёнки (pitch_scale меняется каждый кадр). Играет в шину Music (громкость — Settings).
## Main и меню вызывают on(событие) — коллапс ломает музыку, починка чинит.
class_name Music
extends Node

const DATA := "res://data/music.json"
## Высота записанных нот инструментов (MIDI): до первой октавы и до малой октавы.
const KEY_BASE := 60
const BASS_BASE := 48

var logic: MusicLogic
var _players := {}
var _base_pitch := {}
var _silent := DisplayServer.get_name() == "headless"

func _ready() -> void:
	# Играет и на паузе: «лифтовая» музыка в комнате ожидания — тоже шутка.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.ensure()
	var d := DataFile.read(DATA)
	logic = MusicLogic.new().configure(d)
	logic.rng.randomize()
	var vol := float(d.get("volume_db", -10.0))
	for v in ["lead", "bass"]:
		var p := AudioStreamPlayer.new()
		p.stream = Synth.lift_key() if v == "lead" else Synth.lift_bass()
		p.volume_db = vol if v == "lead" else vol + 2.0
		p.bus = &"Music"
		add_child(p)
		_players[v] = p
		_base_pitch[v] = 1.0

## Событие игры: collapse, explosion, chain, index_max — ломают; built, repaired — чинят.
func on(event: String) -> void:
	logic.on(event)

func _process(delta: float) -> void:
	for ev in logic.tick(delta):
		var p: AudioStreamPlayer = _players.get(ev.voice)
		if p == null:
			continue
		var base := KEY_BASE if ev.voice == "lead" else BASS_BASE
		_base_pitch[ev.voice] = pow(2.0, (float(ev.midi - base) + float(ev.cents) / 100.0) / 12.0)
		p.pitch_scale = _base_pitch[ev.voice]
		# Без окна (автотесты, сервер) звука нет — ноты только считаются логикой,
		# иначе Godot при выходе жалуется на «утечку» недоигранных нот.
		if not _silent:
			p.play()
	# «Плавание» плёнки: высота всех голосов чуть качается, когда музыка сломана.
	var w := 1.0 + logic.wobble()
	for v in _players:
		var p: AudioStreamPlayer = _players[v]
		if p.playing:
			p.pitch_scale = maxf(float(_base_pitch[v]) * w, 0.05)

## Остановить звук при выходе (иначе Godot жалуется на «утечку» играющих нот).
func _exit_tree() -> void:
	for p in _players.values():
		p.stop()
		p.stream = null
