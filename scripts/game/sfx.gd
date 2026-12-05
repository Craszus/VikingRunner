class_name Sfx
## Placeholder sounds generated in code (no audio files in phase 1).

const RATE := 22050


## Two short falling beeps.
static func warning() -> AudioStreamWAV:
	var data := PackedByteArray()
	for tone: float in [990.0, 740.0]:
		for i in int(RATE * 0.12):
			var t := float(i) / RATE
			var fade := minf(1.0, minf(t, 0.12 - t) * 80.0)
			var value := signf(sin(TAU * tone * t)) * 0.35 * fade
			data.append_array(_sample(value))
		for i in int(RATE * 0.04):
			data.append_array(_sample(0.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


static func _sample(value: float) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(2)
	bytes.encode_s16(0, int(value * 32767.0))
	return bytes
