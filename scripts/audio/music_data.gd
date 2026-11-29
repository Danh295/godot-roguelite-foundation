class_name MusicData
extends Resource
## One music track. Either a real audio file in [member stream], or a
## synthesised placeholder loop built from a short note sequence.

@export var id: StringName
## A real (looping) track. When set, the synth settings below are ignored.
@export var stream: AudioStream
@export var volume_db: float = -8.0

@export_group("Placeholder synth")
@export var bpm: float = 100.0
@export var steps_per_beat: int = 2
## Hz of semitone 0.
@export var root_frequency: float = 220.0
@export var wave: ToneSynth.Wave = ToneSynth.Wave.TRIANGLE
## Lead melody, one entry per step, in semitones from the root.
## [constant ToneSynth.REST] (-100) is a silent step.
@export var notes: PackedInt32Array = PackedInt32Array([0, 3, 7, 3])
## Bass line an octave down; cycled if shorter than [member notes].
@export var bass_notes: PackedInt32Array = PackedInt32Array()
