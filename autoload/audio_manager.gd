extends Node
## Plays sound effects and music, and decides which gameplay event makes
## which sound.
##
## Gameplay never calls this: it emits EventBus signals and the table in
## [method _connect_events] maps them to sound ids. Sounds are data
## ([SfxData] / [MusicData] resources discovered by folder scan), so adding or
## replacing one needs no code.

const SFX_DIRECTORY: String = "res://resources/audio/sfx"
const MUSIC_DIRECTORY: String = "res://resources/audio/music"
const SFX_BUS: StringName = &"SFX"
const MUSIC_BUS: StringName = &"Music"
## Simultaneous sound effects. More are simply voice-stolen, oldest first.
const SFX_VOICES: int = 12
## The same sound is not restarted within this window, so twenty enemies hit
## on one frame make one sound instead of a deafening stack.
const MIN_REPEAT_MSEC: int = 35

var current_music: StringName = &""

var _sfx: Dictionary[StringName, SfxData] = {}
var _music: Dictionary[StringName, MusicData] = {}
# Synthesised streams are built on first use, then kept.
var _stream_cache: Dictionary[StringName, AudioStream] = {}
var _last_played_msec: Dictionary[StringName, int] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _music_players: Array[AudioStreamPlayer] = []
var _active_music_player: int = 0
var _music_tween: Tween
# False when there is no audio device (headless runs, CI). Streams are still
# resolved and assigned, but playback is never started: on the Dummy driver a
# playback that is still running when the process quits is reported by the
# engine as "ObjectDB instances leaked at exit" (verified on 4.6).
var _has_output: bool = true


func _ready() -> void:
	# UI sounds and music must keep playing on the pause screen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_has_output = AudioServer.get_driver_name() != "Dummy"
	for i in SFX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = SFX_BUS
		add_child(voice)
		_voices.append(voice)
	# Two players so one track can fade out while the next fades in.
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = MUSIC_BUS
		add_child(player)
		_music_players.append(player)
	_load_library(SFX_DIRECTORY)
	_load_library(MUSIC_DIRECTORY)
	_connect_events()


# --- Public API ------------------------------------------------------------

## Plays the effect registered as [param id]. Returns false if unknown or
## throttled; never errors, so a missing sound cannot break gameplay.
func play_sfx(id: StringName) -> bool:
	var data: SfxData = _sfx.get(id)
	if data == null:
		return false
	var now := Time.get_ticks_msec()
	if now - _last_played_msec.get(id, -MIN_REPEAT_MSEC) < MIN_REPEAT_MSEC:
		return false
	_last_played_msec[id] = now
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _get_sfx_stream(data)
	voice.volume_db = data.volume_db
	voice.pitch_scale = 1.0 + randf_range(-data.pitch_variance, data.pitch_variance)
	if _has_output:
		voice.play()
	return true


## Cross-fades to the track registered as [param id]. Asking for the track
## that is already playing does nothing, so callers need not check.
func play_music(id: StringName, fade_seconds: float = 0.8) -> bool:
	if id == current_music:
		return true
	var data: MusicData = _music.get(id)
	if data == null:
		return false
	current_music = id
	var outgoing := _music_players[_active_music_player]
	_active_music_player = 1 - _active_music_player
	var incoming := _music_players[_active_music_player]
	incoming.stream = _get_music_stream(data)
	incoming.volume_db = -60.0
	if _has_output:
		incoming.play()
	_fade(incoming, data.volume_db, outgoing, fade_seconds)
	return true


func stop_music(fade_seconds: float = 0.8) -> void:
	current_music = &""
	_fade(null, 0.0, _music_players[_active_music_player], fade_seconds)


func has_sfx(id: StringName) -> bool:
	return _sfx.has(id)


func has_music(id: StringName) -> bool:
	return _music.has(id)


## Adds or replaces a sound at runtime (mods, tests).
func register_sfx(data: SfxData) -> void:
	_sfx[data.id] = data
	_stream_cache.erase(data.id)


func register_music(data: MusicData) -> void:
	_music[data.id] = data
	_stream_cache.erase(data.id)


# --- Internals -------------------------------------------------------------

## The one place that says which event makes which sound.
func _connect_events() -> void:
	EventBus.player_shot.connect(play_sfx.bind(&"shoot"))
	EventBus.player_dashed.connect(play_sfx.bind(&"dash"))
	EventBus.player_died.connect(play_sfx.bind(&"player_die"))
	EventBus.level_cleared.connect(play_sfx.bind(&"level_clear"))
	EventBus.exit_entered.connect(play_sfx.bind(&"portal"))
	EventBus.player_damaged.connect(func(_info: DamageInfo) -> void: play_sfx(&"player_hurt"))
	EventBus.enemy_hit.connect(func(_enemy: Node2D, _info: DamageInfo) -> void: play_sfx(&"enemy_hit"))
	EventBus.enemy_died.connect(func(_enemy: Node2D) -> void: play_sfx(&"enemy_die"))
	EventBus.enemy_attack_telegraphed.connect(func(_enemy: Node2D) -> void: play_sfx(&"telegraph"))
	EventBus.enemy_shot.connect(func(_enemy: Node2D) -> void: play_sfx(&"enemy_shoot"))
	EventBus.projectile_hit_world.connect(func(_at: Vector2, _color: Color) -> void: play_sfx(&"wall_hit"))
	EventBus.upgrade_acquired.connect(func(_upgrade: UpgradeData) -> void: play_sfx(&"upgrade"))
	# Pickup and UI sounds are derived from the event's kind, so a new pickup
	# kind or UI cue only needs a matching SfxData resource.
	EventBus.pickup_collected.connect(
		func(kind: StringName, _amount: int, _at: Vector2) -> void: play_sfx(StringName("pickup_%s" % kind)))
	EventBus.ui_feedback.connect(func(kind: StringName) -> void: play_sfx(StringName("ui_%s" % kind)))
	EventBus.music_requested.connect(func(id: StringName) -> void: play_music(id))


func _load_library(directory: String) -> void:
	var files := DirAccess.get_files_at(directory)
	for file in files:
		# Exported builds list resources as "name.tres.remap".
		var resource_file := file.trim_suffix(".remap")
		if resource_file.get_extension() not in ["tres", "res"]:
			continue
		var resource := load(directory.path_join(resource_file))
		if resource is SfxData and (resource as SfxData).id != &"":
			_sfx[(resource as SfxData).id] = resource
		elif resource is MusicData and (resource as MusicData).id != &"":
			_music[(resource as MusicData).id] = resource


func _get_sfx_stream(data: SfxData) -> AudioStream:
	if data.stream != null:
		return data.stream
	if not _stream_cache.has(data.id):
		_stream_cache[data.id] = ToneSynth.make_sfx(data)
	return _stream_cache[data.id]


func _get_music_stream(data: MusicData) -> AudioStream:
	if data.stream != null:
		return data.stream
	var key := StringName("music/%s" % data.id)
	if not _stream_cache.has(key):
		_stream_cache[key] = ToneSynth.make_music(data)
	return _stream_cache[key]


func _fade(incoming: AudioStreamPlayer, target_db: float, outgoing: AudioStreamPlayer, seconds: float) -> void:
	if _music_tween != null:
		_music_tween.kill()
	var fading_out := outgoing != null and outgoing.playing
	# Nothing audible to fade (always the case without an audio device):
	# finish at once rather than start a tween with no steps.
	if seconds <= 0.0 or (incoming == null and not fading_out) or not _has_output:
		if incoming != null:
			incoming.volume_db = target_db
		if outgoing != null:
			outgoing.stop()
		return
	_music_tween = create_tween().set_parallel(true)
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	if incoming != null:
		_music_tween.tween_property(incoming, "volume_db", target_db, seconds)
	if fading_out:
		_music_tween.tween_property(outgoing, "volume_db", -60.0, seconds)
		_music_tween.chain().tween_callback(outgoing.stop)
