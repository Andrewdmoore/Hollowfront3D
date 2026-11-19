class_name Synth
extends RefCounted
## Small sounds made in code (no files): radio static, a plucked guitar string, a soft drone, wind. Each is an
## AudioStreamWAV (16-bit mono, RATE Hz); the loops loop. The intro cinematic's sound bed (IntroCinematic).

const RATE := 22050


## Radio static: white noise through a one-pole low-pass (`tone` 0..1: 1 = bright hiss), with soft crackles.
static func static_loop(seconds := 3.0, tone := 0.55, level := 0.5, crackle := 0.004) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in n:
		y += (rng.randf_range(-1.0, 1.0) - y) * tone
		var c := rng.randf_range(-1.0, 1.0) * 2.5 if rng.randf() < crackle else 0.0
		out[i] = (y + c) * level
	return _wav(_seam(out), true)


## Wind: low, slowly swelling noise.
static func wind_loop(seconds := 6.0, level := 0.6) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var y2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in n:
		y += (rng.randf_range(-1.0, 1.0) - y) * 0.06
		y2 += (y - y2) * 0.12
		var swell := 0.55 + 0.45 * sin(TAU * float(i) / n * 2.0) * sin(TAU * float(i) / n * 3.0 + 1.0)
		out[i] = y2 * 6.0 * swell * level
	return _wav(_seam(out), true)


## A plucked string (Karplus-Strong): `freq` Hz ringing out over `seconds`, a little body resonance.
static func pluck(freq := 110.0, seconds := 5.0, level := 0.55, damping := 0.996) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var period := maxi(2, int(RATE / freq))
	var buf := PackedFloat32Array()
	buf.resize(period)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq * 10.0)
	for i in period:
		buf[i] = rng.randf_range(-1.0, 1.0)
	var out := PackedFloat32Array()
	out.resize(n)
	var idx := 0
	var body := 0.0
	for i in n:
		var a := buf[idx]
		var b := buf[(idx + 1) % period]
		var v := (a + b) * 0.5 * damping
		buf[idx] = v
		idx = (idx + 1) % period
		body += (a - body) * 0.25                       # (a soft low-pass: a warm, round note)
		out[i] = body * level * minf(1.0, float(n - i) / (RATE * 0.5))
	return _wav(out, false)


## A soft sustained chord: sines at `freqs` Hz, slowly breathing; loops.
static func drone(freqs: Array, seconds := 8.0, level := 0.18) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in freqs.size():
			var f := roundf(seconds * float(freqs[k])) / seconds        # (whole cycles per loop: a clean seam)
			v += sin(TAU * f * t) * (0.8 + 0.2 * sin(TAU * t / seconds * (k + 1)))
		out[i] = v / maxf(freqs.size(), 1) * level
	return _wav(out, true)


## An engine hum (a shuttle's cabin): a low fundamental and its harmonics, slowly throbbing, a little rumble; loops.
static func hum(seconds := 4.0, level := 0.35) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in n:
		var t := float(i) / RATE
		var f := roundf(48.0 * seconds) / seconds
		var tone := sin(TAU * f * t) + 0.5 * sin(TAU * f * 2.0 * t) + 0.25 * sin(TAU * f * 3.0 * t)
		y += (rng.randf_range(-1.0, 1.0) - y) * 0.03
		var throb := 0.85 + 0.15 * sin(TAU * t * 2.0 / seconds * 2.0)
		out[i] = (tone * 0.5 + y * 3.0) * throb * level
	return _wav(_seam(out), true)


## A gust of wind (a ramp dropping open on the ash): a swell of low noise, ~2.5 s, once.
static func gust(seconds := 2.6, level := 0.7) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var y2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in n:
		var t := float(i) / n
		y += (rng.randf_range(-1.0, 1.0) - y) * 0.09
		y2 += (y - y2) * 0.2
		var env := minf(t / 0.18, 1.0) * pow(1.0 - t, 1.6)
		out[i] = y2 * 5.0 * env * level
	return _wav(out, false)


## Cross-fades a loop's end into its start (no click at the seam).
## Applause: `hands` people clapping (each a train of short noise bursts, a little out of time), swelling in and
## dying away over `seconds` (Outpost-42's ceremony).
static func applause(seconds := 5.0, hands := 40, level := 0.5) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var a := PackedFloat32Array()
	a.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for h in hands:
		var t := rng.randf_range(0.0, 0.4)
		var period := rng.randf_range(0.17, 0.26)
		var amp := rng.randf_range(0.4, 1.0) / sqrt(float(hands)) * level * 3.0
		var tone := rng.randf_range(0.3, 0.8)
		while t < seconds - 0.05:
			var i0 := int(t * RATE)
			var lp := 0.0
			for j in int(RATE * 0.018):
				if i0 + j >= n:
					break
				lp = lp + tone * (rng.randf_range(-1.0, 1.0) - lp)
				a[i0 + j] += lp * amp * exp(-float(j) / (RATE * 0.004))
			t += period * rng.randf_range(0.9, 1.1)
	for i in n:
		var k := float(i) / n
		a[i] *= minf(k / 0.12, 1.0) * minf((1.0 - k) / 0.35, 1.0)
	return _wav(a, false)


## A crowd's murmur: low, shifting babble (band-limited noise with slow swells), looped (Outpost-42's streets).
static func murmur(seconds := 6.0, level := 0.35) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var a := PackedFloat32Array()
	a.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp1 := 0.0
	var lp2 := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		lp1 += 0.18 * (w - lp1)
		lp2 += 0.05 * (lp1 - lp2)
		var t := float(i) / RATE
		var swell := 0.6 + 0.25 * sin(t * 1.7) + 0.15 * sin(t * 4.3 + 1.0)
		a[i] = (lp1 - lp2) * swell * level * 2.5
	return _wav(_seam(a), true)


static func _seam(a: PackedFloat32Array) -> PackedFloat32Array:
	var n := a.size()
	var f := mini(int(RATE * 0.15), n / 4)
	for i in f:
		var k := float(i) / f
		a[n - f + i] = a[n - f + i] * (1.0 - k) + a[i] * k
	return a


static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w
