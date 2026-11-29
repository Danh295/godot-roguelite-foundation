class_name ToneSynth
extends RefCounted
## Renders [SfxData] and [MusicData] into AudioStreamWAV at runtime.
##
## This is what lets the project ship with sound and zero audio files. It is
## deliberately simple (one oscillator, linear envelope); it only has to be
## good enough to tell events apart until real assets replace it.

enum Wave { SINE, SQUARE, SAW, TRIANGLE, NOISE }

const MIX_RATE: int = 22050
## Semitone value meaning "silence for this step" in MusicData.notes.
const REST: int = -100


static func make_sfx(data: SfxData) -> AudioStreamWAV:
	var count := maxi(1, int(data.duration * MIX_RATE))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	# Seeded by id so noise-based sounds are identical on every launch.
	rng.seed = hash(data.id)
	var phase := 0.0
	var attack_samples := maxf(1.0, data.attack * MIX_RATE)
	for i in count:
		var t := float(i) / count
		# Exponential-ish sweep sounds more natural than a linear one.
		var frequency := lerpf(data.frequency_start, data.frequency_end, t * t if data.frequency_end < data.frequency_start else t)
		phase = fmod(phase + frequency / MIX_RATE, 1.0)
		var envelope := minf(1.0, i / attack_samples) * (1.0 - t)
		var value := _oscillator(data.wave, phase, rng)
		if data.noise_mix > 0.0:
			value = lerpf(value, rng.randf_range(-1.0, 1.0), data.noise_mix)
		samples[i] = value * envelope
	return _to_stream(samples, false)


static func make_music(data: MusicData) -> AudioStreamWAV:
	var step_seconds := 60.0 / maxf(data.bpm, 1.0) / maxi(data.steps_per_beat, 1)
	var step_samples := maxi(1, int(step_seconds * MIX_RATE))
	var samples := PackedFloat32Array()
	samples.resize(step_samples * maxi(1, data.notes.size()))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(data.id)
	for step in data.notes.size():
		var semitone := data.notes[step]
		var bass_semitone := data.bass_notes[step % data.bass_notes.size()] if not data.bass_notes.is_empty() else REST
		var lead_frequency := data.root_frequency * pow(2.0, semitone / 12.0)
		var bass_frequency := data.root_frequency * 0.5 * pow(2.0, bass_semitone / 12.0)
		var lead_phase := 0.0
		var bass_phase := 0.0
		for i in step_samples:
			var t := float(i) / step_samples
			var value := 0.0
			if semitone != REST:
				lead_phase = fmod(lead_phase + lead_frequency / MIX_RATE, 1.0)
				# Short pluck: fast attack, decays within the step so the
				# loop point (always a step boundary) is silent and click-free.
				value += _oscillator(data.wave, lead_phase, rng) * minf(1.0, t * 40.0) * pow(1.0 - t, 2.0) * 0.6
			if bass_semitone != REST:
				bass_phase = fmod(bass_phase + bass_frequency / MIX_RATE, 1.0)
				value += _oscillator(Wave.TRIANGLE, bass_phase, rng) * minf(1.0, t * 40.0) * (1.0 - t) * 0.5
			samples[step * step_samples + i] = value
	return _to_stream(samples, true)


static func _oscillator(wave: Wave, phase: float, rng: RandomNumberGenerator) -> float:
	match wave:
		Wave.SINE:
			return sin(phase * TAU)
		Wave.SQUARE:
			return 1.0 if phase < 0.5 else -1.0
		Wave.SAW:
			return phase * 2.0 - 1.0
		Wave.TRIANGLE:
			return 1.0 - 4.0 * absf(phase - 0.5)
		_:
			return rng.randf_range(-1.0, 1.0)


static func _to_stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
