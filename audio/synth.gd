## Синтезированные звуки-заглушки: короткие клипы, посчитанные кодом,
## без звуковых файлов. Позже их можно заменить настоящими звуками.
class_name Synth
extends RefCounted

const RATE := 22050

## Все звуки по именам (для проверки data/gags.json).
const NAMES := ["boing", "poof", "click", "thud", "knock", "clink", "crumble", "whoosh", "fizz", "boom",
	"creak", "pickup", "ding", "pop", "squeak", "clap", "whistle", "sneeze", "slide", "fanfare",
	"stamp", "calc"]

## Звук по имени (для SfxBank).
static func by_name(n: String) -> AudioStreamWAV:
	match n:
		"boing": return boing()
		"poof": return poof()
		"click": return click()
		"thud": return thud()
		"knock": return knock()
		"clink": return clink()
		"crumble": return crumble()
		"whoosh": return whoosh()
		"fizz": return fizz()
		"boom": return boom()
		"creak": return creak()
		"pickup": return pickup()
		"ding": return ding()
		"pop": return pop()
		"squeak": return squeak()
		"clap": return clap()
		"whistle": return whistle()
		"sneeze": return sneeze()
		"slide": return slide_whistle()
		"fanfare": return fanfare()
		"stamp": return stamp()
		"calc": return calc()
	push_warning("Нет звука «%s»" % n)
	return click()

## «Резинка»: звук «бо-ойнг» с плывущей высотой.
static func boing() -> AudioStreamWAV:
	return _make(0.35, func(t: float, k: float) -> float:
		var f := 180.0 + 120.0 * sin(t * 38.0) * (1.0 - k)
		return sin(TAU * f * t) * (1.0 - k) * 0.5)

## «Пуф»: шум с быстрым затуханием (телепорт напарника).
static func poof() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return _make(0.25, func(_t: float, k: float) -> float:
		return rng.randf_range(-1.0, 1.0) * pow(1.0 - k, 2.0) * 0.4)

## «Щёлк»: смена героя.
static func click() -> AudioStreamWAV:
	return _make(0.08, func(t: float, k: float) -> float:
		return sin(TAU * (900.0 - 500.0 * k) * t) * (1.0 - k) * 0.4)

## Этап 4. Удар киркой по земле: глухой «тук».
static func thud() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	return _make(0.12, func(t: float, k: float) -> float:
		return (sin(TAU * (110.0 - 50.0 * k) * t) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.25) * pow(1.0 - k, 2.0))

## Удар по дереву: звонкий «ток».
static func knock() -> AudioStreamWAV:
	return _make(0.1, func(t: float, k: float) -> float:
		return (sin(TAU * 420.0 * t) * 0.5 + sin(TAU * 260.0 * t) * 0.3) * pow(1.0 - k, 3.0))

## Удар по камню и коренной породе: металлический «дзынь».
static func clink() -> AudioStreamWAV:
	return _make(0.22, func(t: float, k: float) -> float:
		return (sin(TAU * 1850.0 * t) * 0.35 + sin(TAU * 2630.0 * t) * 0.2) * pow(1.0 - k, 3.0))

## Блок рассыпался: шорох мелких камешков.
static func crumble() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	return _make(0.3, func(t: float, k: float) -> float:
		var grit := rng.randf_range(-1.0, 1.0) * (0.5 + 0.5 * sin(TAU * 31.0 * t))
		return grit * pow(1.0 - k, 1.5) * 0.35)

## Взмах кирки: короткий «вжух».
static func whoosh() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	return _make(0.12, func(_t: float, k: float) -> float:
		return rng.randf_range(-1.0, 1.0) * sin(PI * k) * 0.15)

## Фитиль зажёгся: шипение.
static func fizz() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	return _make(0.35, func(t: float, k: float) -> float:
		return rng.randf_range(-1.0, 1.0) * (0.6 + 0.4 * sin(TAU * 60.0 * t)) * (1.0 - k) * 0.2)

## Взрыв: низкий «бум» с шумом и длинным хвостом.
static func boom() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var low := [0.0]  # массив: лямбда меняет значение между отсчётами
	return _make(0.9, func(t: float, k: float) -> float:
		# Простой фильтр низких частот делает шум «глухим», как в шахте.
		low[0] = lerpf(low[0], rng.randf_range(-1.0, 1.0), 0.08)
		var body := sin(TAU * (70.0 - 40.0 * k) * t) * pow(1.0 - k, 3.0)
		return (low[0] * 2.2 * pow(1.0 - k, 1.6) + body * 0.7) * 0.8)

## Скрип крепи или шатающегося потолка: низкий «и-и-ы» с дрожанием.
static func creak() -> AudioStreamWAV:
	return _make(0.5, func(t: float, k: float) -> float:
		var f := 95.0 + 40.0 * sin(t * 9.0) + 15.0 * sin(t * 61.0)
		var saw := fmod(t * f, 1.0) * 2.0 - 1.0
		return saw * sin(PI * k) * 0.22)

## Подобрал ресурс: короткое «дзинь» вверх.
static func pickup() -> AudioStreamWAV:
	return _make(0.12, func(t: float, k: float) -> float:
		return sin(TAU * (700.0 + 500.0 * k) * t) * (1.0 - k) * 0.3)

# Считает клип длиной seconds; fn(время, доля 0..1) → отсчёт -1..1.
# --- Этап 6в: звуки гэгов ----------------------------------------------------

## Каска: высокое звонкое «дзынь» с долгим хвостом.
static func ding() -> AudioStreamWAV:
	return _make(0.45, func(t: float, k: float) -> float:
		return (sin(TAU * 1320.0 * t) * 0.3 + sin(TAU * 1980.0 * t) * 0.15) * pow(1.0 - k, 2.5))

## Лампа лопнула: короткий «чпок».
static func pop() -> AudioStreamWAV:
	return _make(0.09, func(t: float, k: float) -> float:
		return sin(TAU * (520.0 - 380.0 * k) * t) * pow(1.0 - k, 2.0) * 0.5)

## Писк летучей мыши или крота.
static func squeak() -> AudioStreamWAV:
	return _make(0.16, func(t: float, k: float) -> float:
		var f := 2100.0 + 700.0 * sin(PI * k)
		return sin(TAU * f * t) * sin(PI * k) * 0.22)

## Хлопок в ладоши.
static func clap() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	return _make(0.07, func(_t: float, k: float) -> float:
		return rng.randf_range(-1.0, 1.0) * pow(1.0 - k, 4.0) * 0.55)

## Насвистывание: три ноты вверх-вниз.
static func whistle() -> AudioStreamWAV:
	return _make(0.6, func(t: float, k: float) -> float:
		var notes := [1050.0, 1320.0, 1180.0]
		var f: float = notes[mini(int(k * 3.0), 2)]
		var env := sin(PI * fmod(k * 3.0, 1.0))
		return sin(TAU * f * t + sin(TAU * 6.0 * t) * 0.8) * env * 0.18)

## Чих земли: вдох вверх и шумный «пчхи».
static func sneeze() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	return _make(0.42, func(t: float, k: float) -> float:
		if k < 0.45:
			return sin(TAU * (300.0 + 500.0 * k) * t) * k * 0.25
		var q := (k - 0.45) / 0.55
		return rng.randf_range(-1.0, 1.0) * pow(1.0 - q, 2.0) * 0.45)

## «Скользящий свисток» вниз: что-то падает.
static func slide_whistle() -> AudioStreamWAV:
	var ph := [0.0]
	return _make(0.5, func(_t: float, k: float) -> float:
		ph[0] += TAU * (1500.0 - 1100.0 * k) / RATE
		return sin(ph[0]) * (1.0 - k * 0.6) * 0.2)

static func _make(seconds: float, fn: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := clampf(fn.call(float(i) / RATE, float(i) / n), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s

## Этап 8. Фанфары из «лифтовой музыки» за цепочку от 5 звеньев: бодрое
## арпеджио до-ми-соль-до с дрожащей «трубой» и чуть фальшивой последней нотой.
static func fanfare() -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5 * 0.985]
	var lens: Array[float] = [0.13, 0.13, 0.13, 0.55]
	var total := 0.0
	for l in lens:
		total += l
	return _make(total, func(t: float, _k: float) -> float:
		var start := 0.0
		for i in notes.size():
			if t < start + lens[i]:
				var lt: float = t - start
				var lk: float = lt / lens[i]
				var f: float = notes[i] * (1.0 + 0.012 * sin(TAU * 6.0 * lt))
				# «Труба»: несколько гармоник, мягкая атака, затухание.
				var v: float = sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.25 + sin(TAU * f * 3.0 * t) * 0.12
				var env: float = minf(1.0, lt / 0.02) * (1.0 - lk * (0.3 if i < 3 else 1.0))
				return v * env * 0.45
			start += lens[i]
		return 0.0)

# --- Этап 16: звуки бюрократии и «лифтовая» музыка (GDD 7H) ----------------------

## Штамп: глухой удар резины о бумагу с коротким «шлепком» бумаги.
static func stamp() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	return _make(0.18, func(t: float, k: float) -> float:
		var body := sin(TAU * (160.0 - 90.0 * k) * t) * pow(1.0 - k, 4.0)
		var paper := rng.randf_range(-1.0, 1.0) * maxf(0.0, 1.0 - k * 6.0) * 0.5
		return (body * 0.8 + paper) * 0.7)

## «Пинг» калькулятора: короткий чистый писк (аудитор считает).
static func calc() -> AudioStreamWAV:
	return _make(0.07, func(t: float, k: float) -> float:
		var sq := 1.0 if sin(TAU * 2350.0 * t) > 0.0 else -1.0
		return sq * (1.0 - k) * 0.18)

## Нота «электропиано» для лифтовой музыки — до первой октавы (MIDI 60), 0,9 с.
## Другие ноты — та же запись с другим pitch_scale (scripts/audio/Music.gd).
static func lift_key() -> AudioStreamWAV:
	var f := 261.63
	return _make(0.9, func(t: float, k: float) -> float:
		var env := minf(1.0, t / 0.01) * pow(1.0 - k, 2.2)
		var trem := 1.0 + 0.15 * sin(TAU * 5.0 * t)
		var v := sin(TAU * f * t) * 0.6 + sin(TAU * f * 2.0 * t) * 0.22 * (1.0 - k) + sin(TAU * f * 3.0 * t) * 0.08 * (1.0 - k)
		return v * env * trem * 0.5)

## Мягкий бас — до малой октавы (MIDI 48), 0,6 с.
static func lift_bass() -> AudioStreamWAV:
	var f := 130.81
	return _make(0.6, func(t: float, k: float) -> float:
		var env := minf(1.0, t / 0.015) * pow(1.0 - k, 1.5)
		return (sin(TAU * f * t) * 0.8 + sin(TAU * f * 2.0 * t) * 0.15) * env * 0.55)

