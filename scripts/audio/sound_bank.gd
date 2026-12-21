extends RefCounted
## Synthesised sound effects: no audio file in the project yet, every sound is
## computed here as 16-bit samples and wrapped in an AudioStreamWAV. Each sound
## is deterministic (fixed noise seed). Real recordings can replace any of them
## later by keeping the same names in build_all().

const RATE := 44100
## Rate of the background drum loop: 65 BPM is exactly 30000 samples per beat at
## 32500 Hz, so the loop has no rounding drift.
const DRUM_RATE := 32500
const BPM := 65.0
## Audio buses (created by the Settings autoload).
const BUS_SFX := &"Effets"
const BUS_AMBIENCE := &"Ambiance"


## Sound name -> Array of AudioStreamWAV (variants, one is picked at random).
static func build_all() -> Dictionary:
	return {
		&"step": [_step(0), _step(1), _step(2)],
		&"jump": [_jump()],
		&"land": [_land()],
		&"air_jump": [_air_jump()],
		&"bow": [_bow()],
		&"block": [_block()],
		&"drum_hit": [_drum_hit()],
		&"drum_soft": [_drum_beat(false)],
	}


## The blip that sounds with each red pulse of an enemy: a short, bright ping that drops
## a little in pitch. The enemies play it higher or lower to tell their kinds apart.
static func pulse_blip() -> AudioStreamWAV:
	var count := int(RATE * 0.18)
	var data := PackedFloat32Array()
	data.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		phase += TAU * (760.0 - 180.0 * minf(t * 6.0, 1.0)) / RATE
		var env := minf(t / 0.003, 1.0) * exp(-t * 26.0)
		data[i] = (sin(phase) + sin(phase * 2.0) * 0.35) * env
	return _stream(data, 0.8, RATE)


## One beat of the drum, not looping: what the enemies play on every beat.
static func drum_soft() -> AudioStreamWAV:
	return _drum_beat(false)


## One beat of the background drum, looping: deep, round and quiet.
static func drum_loop() -> AudioStreamWAV:
	return _drum_beat(true)


static func _step(variant: int) -> AudioStreamWAV:
	var rng := _rng(100 + variant)
	var count := int(RATE * 0.16)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var high := 0.0
	var body_freq := 78.0 + variant * 9.0
	for i in count:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += 0.22 * (noise - low)
		high += 0.5 * (noise - high)
		# Leaf rustle (brighter, lingers) over a soft thud of the heel.
		var rustle := (high - low) * exp(-t * 26.0) * 0.55
		var scuff := low * exp(-t * 55.0) * 1.3
		var thud := sin(TAU * body_freq * t) * exp(-t * 48.0) * 0.8
		data[i] = rustle + scuff + thud
	return _stream(data, 0.8, RATE)


static func _jump() -> AudioStreamWAV:
	var rng := _rng(200)
	var length := 0.3
	var count := int(RATE * length)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var u := t / length
		# Air rushing up: the filter opens as the push-off fades.
		low += lerpf(0.04, 0.3, u) * (rng.randf_range(-1.0, 1.0) - low)
		var air := low * sin(PI * u) * 1.6
		phase += TAU * lerpf(150.0, 70.0, minf(t * 8.0, 1.0)) / RATE
		var push := sin(phase) * exp(-t * 26.0) * 0.9
		data[i] = air + push
	return _stream(data, 0.7, RATE)


static func _land() -> AudioStreamWAV:
	var rng := _rng(300)
	var count := int(RATE * 0.22)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		low += 0.18 * (rng.randf_range(-1.0, 1.0) - low)
		phase += TAU * lerpf(95.0, 48.0, minf(t * 14.0, 1.0)) / RATE
		data[i] = sin(phase) * exp(-t * 20.0) + low * exp(-t * 40.0) * 1.2
	return _stream(data, 0.8, RATE)


## The second jump: a rising, airy chime as the ring of air forms.
static func _air_jump() -> AudioStreamWAV:
	var rng := _rng(400)
	var length := 0.5
	var count := int(RATE * length)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var phase_a := 0.0
	var phase_b := 0.0
	for i in count:
		var t := float(i) / RATE
		var u := t / length
		var freq := lerpf(330.0, 880.0, 1.0 - exp(-t * 7.0))
		phase_a += TAU * freq / RATE
		phase_b += TAU * freq * 1.505 / RATE
		var env := minf(t / 0.012, 1.0) * exp(-t * 6.5)
		low += lerpf(0.05, 0.4, u) * (rng.randf_range(-1.0, 1.0) - low)
		var whoosh := low * sin(PI * minf(u * 1.4, 1.0)) * 1.3
		data[i] = (sin(phase_a) * 0.6 + sin(phase_b) * 0.25) * env + whoosh * 0.6
	return _stream(data, 0.65, RATE)


## Bow shot: the string twangs, then the arrow hisses away.
static func _bow() -> AudioStreamWAV:
	var rng := _rng(500)
	var length := 0.55
	var count := int(RATE * length)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var u := t / length
		# The pitch of the string drops a little as the vibration settles.
		phase += TAU * lerpf(215.0, 168.0, 1.0 - exp(-t * 40.0)) / RATE
		var string_tone := (
			(sin(phase) + sin(phase * 2.0) * 0.5 + sin(phase * 3.0) * 0.25) * exp(-t * 11.0)
		)
		var noise := rng.randf_range(-1.0, 1.0)
		low += 0.55 * (noise - low)
		var click := low * exp(-t * 160.0) * 1.2
		var hiss := (noise - low) * sin(PI * minf(u * 1.6, 1.0)) * 0.35 * exp(-t * 4.0)
		data[i] = string_tone * 0.7 + click + hiss
	return _stream(data, 0.75, RATE)


## Parry: the shield catches the blow, a dull wooden crack with a metallic ring.
static func _block() -> AudioStreamWAV:
	var rng := _rng(600)
	var count := int(RATE * 0.7)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var phase := 0.0
	var partials := [[612.0, 0.33, 9.0], [1137.0, 0.22, 12.0], [1874.0, 0.12, 16.0]]
	for i in count:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += 0.35 * (noise - low)
		var crack := (noise * 0.5 + low) * exp(-t * 75.0)
		phase += TAU * lerpf(165.0, 105.0, minf(t * 20.0, 1.0)) / RATE
		var wood := sin(phase) * exp(-t * 22.0) * 0.9
		var ring := 0.0
		for partial: Array in partials:
			ring += sin(TAU * partial[0] * t) * partial[1] * exp(-t * partial[2])
		data[i] = crack + wood + ring
	return _stream(data, 0.85, RATE)


## A stroke on the bard's drum: round, deep, with a short skin slap.
static func _drum_hit() -> AudioStreamWAV:
	var rng := _rng(700)
	var count := int(RATE * 0.8)
	var data := PackedFloat32Array()
	data.resize(count)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		phase += TAU * (66.0 + 95.0 * exp(-t * 30.0)) / RATE
		var env := minf(t / 0.003, 1.0) * exp(-t * 5.0)
		var body := (sin(phase) + sin(phase * 1.5) * 0.18) * env
		low += 0.3 * (rng.randf_range(-1.0, 1.0) - low)
		var slap := low * exp(-t * 85.0) * 0.9
		data[i] = body + slap
	return _stream(data, 0.95, RATE)


## The background drum: a soft, very low thump. Looping: one beat long, so the
## beat sits at the loop start.
static func _drum_beat(loop: bool) -> AudioStreamWAV:
	var rate := DRUM_RATE
	var count := int(rate * 60.0 / BPM)
	var data := PackedFloat32Array()
	data.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / rate
		phase += TAU * (47.0 + 62.0 * exp(-t * 24.0)) / rate
		var env := minf(t / 0.008, 1.0) * exp(-t * 5.5)
		# The second harmonic keeps the beat audible on small speakers.
		data[i] = (sin(phase) + sin(phase * 2.0) * 0.32) * env
	var stream := _stream(data, 0.9, rate)
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = count
	return stream


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Normalises the samples to the given peak and encodes them as 16-bit mono.
static func _stream(data: PackedFloat32Array, peak: float, rate: int) -> AudioStreamWAV:
	var loudest := 0.0001
	for sample in data:
		loudest = maxf(loudest, absf(sample))
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	var fade := mini(int(rate * 0.004), data.size())
	for i in data.size():
		var value := data[i] / loudest * peak
		# Short fade out so a sound never ends on a click.
		var left := data.size() - 1 - i
		if left < fade:
			value *= float(left) / fade
		bytes.encode_s16(i * 2, clampi(roundi(value * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = bytes
	return stream
