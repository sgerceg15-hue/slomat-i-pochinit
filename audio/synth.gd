## Синтезированные звуки-заглушки: короткие клипы, посчитанные кодом,
## без звуковых файлов. Позже их можно заменить настоящими звуками.
class_name Synth
extends RefCounted

const RATE := 22050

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
