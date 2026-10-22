extends SceneTree
## Bakes assets/shaders/weathering_noise.png: four tiling noise channels for the weathering shader
## (R: blotches, G: flakes, B: runs / grime, A: dust drifts), 256 x 256.
## Run: godot --headless --path . -s res://tools/build_weathering_noise.gd

const OUT := "res://assets/shaders/weathering_noise.png"
const SIZE := 256


func _initialize() -> void:
	var specs := [[11, 0.018, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 4], [23, 0.035, FastNoiseLite.TYPE_CELLULAR, 1],
		[37, 0.03, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 5], [53, 0.012, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3]]
	var chans: Array[Image] = []
	for s: Array in specs:
		var nz := FastNoiseLite.new()
		nz.seed = s[0]
		nz.frequency = s[1]
		nz.noise_type = s[2]
		nz.fractal_octaves = s[3]
		chans.append(nz.get_seamless_image(SIZE, SIZE, false, false, 0.1, true))
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			img.set_pixel(x, y, Color(chans[0].get_pixel(x, y).r, chans[1].get_pixel(x, y).r, chans[2].get_pixel(x, y).r,
				chans[3].get_pixel(x, y).r))
	img.save_png(OUT)
	print("[weathering_noise] ", OUT)
	quit()
