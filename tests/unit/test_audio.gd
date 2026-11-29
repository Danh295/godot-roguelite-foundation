extends GutTest
## Audio manager: the sound library is complete, placeholders synthesise, and
## events are mapped to sounds.

## Every id the AudioManager event table can ask for.
const EXPECTED_SFX: Array[StringName] = [
	&"shoot", &"dash", &"player_hurt", &"player_die", &"enemy_hit", &"enemy_die",
	&"enemy_shoot", &"telegraph", &"wall_hit", &"pickup_coin", &"pickup_health",
	&"level_clear", &"portal", &"upgrade", &"ui_click", &"ui_hover", &"ui_back", &"ui_error",
]


func after_each() -> void:
	AudioManager.stop_music(0.0)


func _sfx(id: StringName, duration: float = 0.1) -> SfxData:
	var data := SfxData.new()
	data.id = id
	data.duration = duration
	return data


func test_every_mapped_sound_has_a_resource() -> void:
	for id in EXPECTED_SFX:
		assert_true(AudioManager.has_sfx(id), "missing resources/audio/sfx/%s.tres" % id)


func test_every_level_music_id_exists() -> void:
	assert_true(AudioManager.has_music(&"menu"))
	var run: RunConfig = load("res://resources/run/default_run.tres")
	var definitions: Array[LevelDefinition] = []
	definitions.append_array(run.intro_levels)
	definitions.append_array(run.loop_levels)
	for definition in definitions:
		assert_true(AudioManager.has_music(definition.music),
				"level '%s' asks for unknown music '%s'" % [definition.id, definition.music])


func test_unknown_sound_is_ignored_quietly() -> void:
	assert_false(AudioManager.play_sfx(&"does_not_exist"))
	assert_false(AudioManager.play_music(&"does_not_exist"))
	assert_engine_error_count(0)


func test_sfx_plays_and_rapid_repeats_are_throttled() -> void:
	AudioManager.register_sfx(_sfx(&"test_blip"))
	assert_true(AudioManager.play_sfx(&"test_blip"))
	assert_false(AudioManager.play_sfx(&"test_blip"), "same sound again within a few ms")
	# The throttle runs on the real clock; engine timers can run ahead of it
	# during the first frames after launch, so wait on the real clock too.
	var started := Time.get_ticks_msec()
	await wait_until(func() -> bool: return Time.get_ticks_msec() - started > AudioManager.MIN_REPEAT_MSEC * 2, 2.0)
	assert_true(AudioManager.play_sfx(&"test_blip"))


func test_synthesised_sfx_has_the_requested_length() -> void:
	var stream := ToneSynth.make_sfx(_sfx(&"len", 0.5))
	assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_eq(stream.mix_rate, ToneSynth.MIX_RATE)
	assert_almost_eq(stream.get_length(), 0.5, 0.01)
	assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED)


func test_synthesised_sfx_is_not_silent_and_fades_out() -> void:
	var stream := ToneSynth.make_sfx(_sfx(&"loud", 0.2))
	var peak := 0
	for i in range(0, stream.data.size(), 2):
		peak = maxi(peak, absi(stream.data.decode_s16(i)))
	assert_gt(peak, 8000)
	assert_lt(absi(stream.data.decode_s16(stream.data.size() - 2)), 400, "ends near zero: no click")


func test_noise_based_sfx_is_deterministic() -> void:
	var data := _sfx(&"noise")
	data.wave = ToneSynth.Wave.NOISE
	assert_eq(ToneSynth.make_sfx(data).data, ToneSynth.make_sfx(data).data)


func test_synthesised_music_loops_over_all_steps() -> void:
	var data := MusicData.new()
	data.id = &"test_track"
	data.bpm = 120.0
	data.steps_per_beat = 2
	data.notes = PackedInt32Array([0, 4, 7, ToneSynth.REST])
	var stream := ToneSynth.make_music(data)
	assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_almost_eq(stream.get_length(), 1.0, 0.01, "4 steps of a quarter second")
	assert_eq(stream.loop_end, stream.data.size() / 2)


func test_real_stream_overrides_the_placeholder() -> void:
	var real := AudioStreamWAV.new()
	var data := _sfx(&"test_real")
	data.stream = real
	AudioManager.register_sfx(data)
	assert_true(AudioManager.play_sfx(&"test_real"))
	var found := false
	for child in AudioManager.get_children():
		if (child as AudioStreamPlayer).stream == real:
			found = true
	assert_true(found, "the assigned stream is what gets played")


func test_music_switches_and_ignores_repeat_requests() -> void:
	assert_true(AudioManager.play_music(&"menu", 0.0))
	assert_eq(AudioManager.current_music, &"menu")
	assert_true(AudioManager.play_music(&"menu", 0.0))
	assert_true(AudioManager.play_music(&"dungeon", 0.0))
	assert_eq(AudioManager.current_music, &"dungeon")
	AudioManager.stop_music(0.0)
	assert_eq(AudioManager.current_music, &"")


func test_stopping_music_with_a_fade_when_nothing_plays_is_harmless() -> void:
	AudioManager.stop_music()
	AudioManager.play_music(&"menu")
	AudioManager.stop_music()
	assert_eq(AudioManager.current_music, &"")
	assert_engine_error_count(0)


func test_music_request_event_changes_the_track() -> void:
	EventBus.music_requested.emit(&"dungeon_alt")
	assert_eq(AudioManager.current_music, &"dungeon_alt")


func test_audio_players_are_routed_to_the_right_buses() -> void:
	var buses := {}
	for child in AudioManager.get_children():
		buses[(child as AudioStreamPlayer).bus] = true
	assert_true(buses.has(&"SFX"))
	assert_true(buses.has(&"Music"))
	assert_eq(buses.size(), 2)
