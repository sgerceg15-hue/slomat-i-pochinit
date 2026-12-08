## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и звука.
##
## Этап 16. Фоновая «лифтовая» музыка, которая ломается (GDD 7H): спокойная мелодия
## по кругу; когда рушится шахта, она «фальшивит» — ноты плывут по высоте, проскакивают,
## попадают мимо на полтона, темп спотыкается, плёнка «плавает». После починки
## (поставили крепь, починили лебёдку) и просто в тишине музыка возвращается в норму.
##
## Логика только решает, КАКУЮ ноту и КОГДА играть и насколько всё сломано; сам звук
## делает адаптер (scripts/audio/Music.gd). Мелодия, бас и числа — data/music.json.
##
## События из tick: {"type": "note", "voice": "lead" | "bass", "midi", "cents" (сдвиг высоты),
##   "beats" (длина в долях), "vel" (громкость 0..1)}.
class_name MusicLogic
extends RefCounted

var cfg := {
	"bpm": 104.0,
	"lead": [],            # [[midi или -1 (пауза), доли], ...]
	"bass": [],
	"hit": {"collapse": 0.35, "explosion": 0.12, "chain": 0.08, "index_max": 0.5},
	"fix": {"built": 0.3, "repaired": 0.6},
	"decay": 0.05,         # в секунду, когда тихо
	"calm_after": 3.0,
	"max_cents": 90.0,     # насколько «плывёт» нота при полной поломке
	"skip": 0.3,           # доля пропущенных нот при полной поломке
	"wrong": 0.3,          # доля нот мимо на полтона
	"drag": 0.25,          # насколько замедляется темп
	"wobble": 0.06,        # «плавание» плёнки (доля высоты) при полной поломке
}
## Насколько сломана музыка: 0 — чисто, 1 — совсем фальшивит.
var broken := 0.0
var calm := 0.0
var t := 0.0
## Случайность передаётся снаружи (для тестов — с фиксированным зерном).
var rng := RandomNumberGenerator.new()
var _voices := {}

func configure(d: Dictionary) -> MusicLogic:
	cfg.merge(d, true)
	for v in ["lead", "bass"]:
		_voices[v] = {"i": 0, "next": 0.0}
	return self

## Что-то случилось: collapse, explosion, chain, index_max — ломает; built, repaired — чинит.
func on(event: String) -> void:
	if cfg.hit.has(event):
		broken = minf(broken + float(cfg.hit[event]), 1.0)
		calm = 0.0
	elif cfg.fix.has(event):
		broken = maxf(broken - float(cfg.fix[event]), 0.0)

## Длина доли в секундах с учётом «спотыкания» темпа.
func beat_len() -> float:
	return 60.0 / float(cfg.bpm) * (1.0 + float(cfg.drag) * broken)

## Сдвиг высоты «плёнки» сейчас (доля, например 0.03 — на 3 % выше).
func wobble() -> float:
	return sin(t * 5.3) * float(cfg.wobble) * broken

func tick(delta: float) -> Array[Dictionary]:
	t += delta
	calm += delta
	if calm >= float(cfg.calm_after):
		broken = maxf(broken - float(cfg.decay) * delta, 0.0)
	var out: Array[Dictionary] = []
	for v in _voices:
		var seq: Array = cfg[v]
		if seq.is_empty():
			continue
		var st: Dictionary = _voices[v]
		st.next -= delta
		while st.next <= 0.0:
			var n: Array = seq[st.i % seq.size()]
			st.i += 1
			var beats := float(n[1])
			st.next += beats * beat_len()
			var midi := int(n[0])
			if midi < 0:
				continue
			if rng.randf() < float(cfg.skip) * broken:
				continue   # нота «проскочила»
			if rng.randf() < float(cfg.wrong) * broken:
				midi += 1 if rng.randf() < 0.5 else -1
			var cents := rng.randf_range(-1.0, 1.0) * float(cfg.max_cents) * broken
			out.append({"type": "note", "voice": v, "midi": midi, "cents": cents, "beats": beats,
				"vel": 1.0 - 0.3 * broken * rng.randf()})
	return out
