## Синтезированные звуки-заглушки: короткие клипы, посчитанные кодом,
## без звуковых файлов. Позже их можно заменить настоящими звуками.
class_name Synth
extends RefCounted

const RATE := 22050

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
