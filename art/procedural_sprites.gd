## Процедурные заглушки: картинки, нарисованные кодом (без файлов арта).
class_name ProceduralSprites
extends RefCounted

## Рисует один тайл 32×32: заливка, тёмная рамка и немного «крапинок».
## seed делает узор одинаковым при каждом запуске.
static func tile_image(fill: Color, dark: Color, seed: int) -> Image:
	var s := Palette.TILE
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	for i in s:
		img.set_pixel(i, s - 1, dark)
		img.set_pixel(s - 1, i, dark)
		img.set_pixel(i, 0, fill.lightened(0.12))
		img.set_pixel(0, i, fill.lightened(0.12))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in 14:
		var x := rng.randi_range(3, s - 5)
		var y := rng.randi_range(3, s - 5)
		img.set_pixel(x, y, dark)
		img.set_pixel(x + 1, y, dark)
	return img

## Собирает все тайлы в одну полоску-атлас (тайлы идут слева направо).
static func tile_atlas(colors: Array) -> Image:
	var s := Palette.TILE
	var atlas := Image.create(s * colors.size(), s, false, Image.FORMAT_RGBA8)
	for i in colors.size():
		var pair: Array = colors[i]
		var tile := tile_image(pair[0], pair[1], 1000 + i)
		atlas.blit_rect(tile, Rect2i(0, 0, s, s), Vector2i(i * s, 0))
	return atlas
