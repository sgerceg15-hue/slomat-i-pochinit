## Набор синтезированных звуков (audio/synth.gd) с возможностью играть
## несколько одинаковых звуков одновременно (например, цепочка взрывов).
class_name SfxBank
extends Node

var _players := {}

## names: имена функций из Synth (например, ["thud", "boom"]).
func setup(names: Array, volume_db: float = -6.0) -> SfxBank:
	Settings.ensure()
	for n in names:
		var p := AudioStreamPlayer.new()
		p.stream = Synth.by_name(n)
		p.volume_db = volume_db
		p.max_polyphony = 4
		p.bus = &"Sfx"   # этап 15: громкость звуков — в настройках (Settings)
		add_child(p)
		_players[n] = p
	return self

func play(n: String, pitch: float = 1.0) -> void:
	if _players.has(n):
		var p: AudioStreamPlayer = _players[n]
		p.pitch_scale = pitch
		p.play()
