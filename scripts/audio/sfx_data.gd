class_name SfxData
extends Resource
## One sound effect. Either a real audio file in [member stream], or (while
## that is empty) a synthesised placeholder described by the fields below.
##
## To replace a placeholder: import an audio file and assign it to
## [member stream] on the matching resource in res://resources/audio/sfx/.
## Nothing else changes; the id is what gameplay events are mapped to.

@export var id: StringName
## A real sound. When set, the synth settings below are ignored.
@export var stream: AudioStream
@export var volume_db: float = 0.0
## Random pitch spread per play (0.1 = +/-10%), so repeats do not sound robotic.
@export_range(0.0, 0.5) var pitch_variance: float = 0.06

@export_group("Placeholder synth")
@export var wave: ToneSynth.Wave = ToneSynth.Wave.SQUARE
@export var frequency_start: float = 440.0
@export var frequency_end: float = 220.0
@export var duration: float = 0.12
@export var attack: float = 0.004
## 0 = pure tone, 1 = pure noise.
@export_range(0.0, 1.0) var noise_mix: float = 0.0
