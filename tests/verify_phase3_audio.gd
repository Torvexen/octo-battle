extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var sfx: Node = root.get_node_or_null("/root/SfxPlayer")
	var gs: Node = root.get_node_or_null("/root/GameState")
	if sfx == null or gs == null:
		printerr("FAIL: missing autoloads")
		quit(1)
		return

	var errors: Array[String] = []

	# 1. Verify all SFX_FILES loaded and valid
	var sfx_files: Dictionary = sfx.SFX_FILES
	for k in sfx_files.keys():
		var path: String = str(sfx_files[k])
		if not ResourceLoader.exists(path):
			errors.append("Missing SFX file: %s (%s)" % [k, path])
			continue
		var st := load(path) as AudioStream
		if st == null or st.get_length() <= 0.04:
			errors.append("Invalid SFX stream: %s" % k)
	print("SFX_FILES checked: %d" % sfx_files.size())

	# 2. Verify all SFX_VARIANTS loaded and rotate cleanly
	var sfx_vars: Dictionary = sfx.SFX_VARIANTS
	for vk in sfx_vars.keys():
		var paths: Array = sfx_vars[vk]
		if paths.size() < 2:
			errors.append("Too few variants for %s" % vk)
		for p in paths:
			var ps: String = str(p)
			if not ResourceLoader.exists(ps):
				errors.append("Missing variant: %s -> %s" % [vk, ps])
				continue
			var st := load(ps) as AudioStream
			if st == null or st.get_length() <= 0.04:
				errors.append("Invalid variant stream: %s" % ps)
	print("SFX_VARIANTS checked: %d groups" % sfx_vars.size())

	# 3. Verify all 14 ANNOUNCER_CLIPS
	var ann_clips: Dictionary = sfx.ANNOUNCER_CLIPS
	if ann_clips.size() != 14:
		errors.append("Expected 14 announcer clips, got %d" % ann_clips.size())
	for ak in ann_clips.keys():
		var ap: String = str(ann_clips[ak])
		if not ResourceLoader.exists(ap):
			errors.append("Missing announcer clip: %s (%s)" % [ak, ap])
			continue
		var st := load(ap) as AudioStream
		if st == null or st.get_length() <= 0.15:
			errors.append("Invalid announcer stream: %s" % ak)
	print("ANNOUNCER_CLIPS checked: %d" % ann_clips.size())

	# 4. Verify all 4 STAGE_AMBIENCE loops
	var amb_map: Dictionary = sfx.STAGE_AMBIENCE
	for sid in range(4):
		var ap: String = str(amb_map.get(sid, ""))
		if not ResourceLoader.exists(ap):
			errors.append("Missing ambience stage %d: %s" % [sid, ap])
			continue
		var st := load(ap) as AudioStream
		if st == null or st.get_length() < 4.5:
			errors.append("Invalid ambience stream stage %d" % sid)
	print("STAGE_AMBIENCE checked: 4")

	# 5. Verify all 3 STINGER_CLIPS
	var stings: Dictionary = sfx.STINGER_CLIPS
	for sk in ["super", "wall_break", "ko"]:
		var sp: String = str(stings.get(sk, ""))
		if not ResourceLoader.exists(sp):
			errors.append("Missing stinger: %s" % sk)
			continue
		var st := load(sp) as AudioStream
		if st == null or st.get_length() <= 0.2:
			errors.append("Invalid stinger stream: %s" % sk)
	print("STINGER_CLIPS checked: 3")

	# 6. Verify all 72 .wav files in assets/sfx are 44,100 Hz studio quality, QOA compressed (compress/mode=2), and ambience loops
	var dir := DirAccess.open("res://assets/sfx")
	var imp_count: int = 0
	var wav_count: int = 0
	var sr_44100_count: int = 0
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if fname.ends_with(".wav"):
				wav_count += 1
				var w_st := load("res://assets/sfx/" + fname) as AudioStreamWAV
				if w_st == null:
					errors.append("Failed to load WAV stream: %s" % fname)
				elif w_st.mix_rate != 44100:
					errors.append("WAV mix_rate != 44100 (%d): %s" % [w_st.mix_rate, fname])
				else:
					sr_44100_count += 1
			elif fname.ends_with(".wav.import"):
				imp_count += 1
				var f := FileAccess.open("res://assets/sfx/" + fname, FileAccess.READ)
				var txt: String = f.get_as_text() if f != null else ""
				if txt.find("compress/mode=2") == -1:
					errors.append("Not QOA compressed: %s" % fname)
				if fname.begins_with("amb_stage_") and txt.find("edit/loop_mode=2") == -1:
					errors.append("Ambience missing loop_mode=2: %s" % fname)
			fname = dir.get_next()
		dir.list_dir_end()
	if wav_count != 72:
		errors.append("Expected 72 WAV files in assets/sfx, got %d" % wav_count)
	print("WAV files checked: %d (44100 Hz: %d, .import QOA: %d)" % [wav_count, sr_44100_count, imp_count])

	# 7. Verify RNG isolation (audio calls must NOT perturb global randi())
	seed(12345)
	var ref_seq: Array[int] = [randi(), randi(), randi(), randi()]
	seed(12345)
	gs.sound_enabled = true
	sfx.play("light_hit", 0.06, -6.0, -1.0, 220.0)
	sfx.play("heavy_hit", 0.06, -6.0, -1.0, 1060.0)
	sfx.play("suction_pummel", 0.04, -5.0, 1.0, 640.0)
	sfx.play_vocal("titan", "attack", 300.0)
	sfx.play_vocal("spark", "super", 900.0)
	sfx.play_stinger("super")
	sfx.play_announcer("first_strike")
	sfx.play_stage_ambience(0)
	var test_seq: Array[int] = [randi(), randi(), randi(), randi()]
	if ref_seq != test_seq:
		errors.append("RNG PERTURBED! ref=%s test=%s" % [str(ref_seq), str(test_seq)])
	sfx.stop_stage_ambience()

	# 8. Verify menu BGM stops stage ambience cleanly
	sfx.play_stage_ambience(2)
	sfx.play_bgm("menu_title")
	if int(sfx._current_ambience_stage) != -1:
		errors.append("Stage ambience did not stop on menu_title BGM")
	sfx.stop_bgm()

	# 9. Verify all 15 BGM tracks load cleanly (> 15s) and assets/music/*.ogg.import use loop=true
	var checked_bgm: Dictionary = {}
	for bkey in sfx.BGM_TRACKS.keys():
		var binfo: Dictionary = sfx.BGM_TRACKS[bkey]
		for slot in ["base", "intense"]:
			var bpath: String = str(binfo.get(slot, ""))
			if bpath == "" or checked_bgm.has(bpath):
				continue
			checked_bgm[bpath] = true
			if not ResourceLoader.exists(bpath):
				errors.append("Missing BGM file: %s" % bpath)
				continue
			var bst := load(bpath) as AudioStream
			if bst == null or bst.get_length() < 15.0:
				errors.append("Invalid/short BGM stream: %s (len=%s)" % [bpath, str(bst.get_length() if bst != null else -1.0)])
	print("BGM unique tracks checked: %d" % checked_bgm.size())

	var mdir := DirAccess.open("res://assets/music")
	var m_imp: int = 0
	if mdir != null:
		mdir.list_dir_begin()
		var mf: String = mdir.get_next()
		while mf != "":
			if mf.ends_with(".ogg.import"):
				m_imp += 1
				var f2 := FileAccess.open("res://assets/music/" + mf, FileAccess.READ)
				var t2: String = f2.get_as_text() if f2 != null else ""
				if t2.find("loop=true") == -1:
					errors.append("Music import missing loop=true: %s" % mf)
			mf = mdir.get_next()
		mdir.list_dir_end()
	if m_imp != 15:
		errors.append("Expected 15 .ogg.import music files, got %d" % m_imp)
	print("Music .import files checked: %d" % m_imp)

	# 10. Verify standalone Climax transition (no simultaneous base+intense layering!) & volume levels
	gs.music_enabled = true
	gs.music_volume = 0.65
	gs.sound_volume = 0.70
	sfx.play_bgm("stage_0")
	var base_st_ref: AudioStream = sfx.bgm_player.stream
	sfx.set_music_climax(true)
	sfx._process(0.1)
	if not bool(sfx._bgm_climax_playing):
		errors.append("Climax did not activate _bgm_climax_playing")
	if sfx.bgm_player.stream == base_st_ref:
		errors.append("Climax did not switch away from base stream on Desktop")
	if sfx.bgm_intense_player != null and sfx.bgm_intense_player.playing:
		errors.append("bgm_intense_player should NOT play simultaneously with standalone climax track")
	sfx.refresh_audio_levels()

	# 11. Verify spatial 2D stereo panning pool & smooth pause muffle ramp
	if sfx._players_2d.size() != 8:
		errors.append("Expected 8 spatial AudioStreamPlayer2D channels, got %d" % sfx._players_2d.size())
	sfx.set_music_muffled(true)
	sfx._process(0.08)
	var mid_muf: float = float(sfx._muffle_amount)
	if mid_muf <= 0.05 or mid_muf >= 0.99:
		errors.append("Smooth pause attenuation did not ramp gradually (mid_muf=%.3f)" % mid_muf)
	sfx._process(0.30)
	if absf(float(sfx._muffle_amount) - 1.0) > 0.01:
		errors.append("Smooth pause attenuation did not settle at 1.0 (got %.3f)" % float(sfx._muffle_amount))
	sfx.set_music_muffled(false)
	sfx._process(0.35)
	if absf(float(sfx._muffle_amount)) > 0.01:
		errors.append("Smooth pause attenuation did not recover to 0.0 (got %.3f)" % float(sfx._muffle_amount))

	# 12. Verify zero-volume guard on play_stage_ambience and Web pause volume attenuation ramp
	gs.sound_volume = 0.0
	sfx.stop_stage_ambience()
	sfx.play_stage_ambience(0)
	if sfx._ambience_player.playing:
		errors.append("play_stage_ambience should not start when sound_volume == 0.0")
	gs.sound_volume = 0.70

	var prev_web: bool = bool(sfx._is_web)
	var prev_unlock: bool = bool(sfx._web_audio_unlocked)
	sfx._is_web = true
	sfx._web_audio_unlocked = true
	sfx.set_music_muffled(false)
	sfx._process(0.35)
	var web_unmuf_db: float = sfx.bgm_player.volume_db
	sfx.set_music_muffled(true)
	sfx._process(0.35)
	var web_muf_db: float = sfx.bgm_player.volume_db
	if (web_unmuf_db - web_muf_db) < 6.5:
		errors.append("Web pause muffle did not attenuate BGM smoothly (unmuf=%.2f muf=%.2f)" % [web_unmuf_db, web_muf_db])
	sfx.set_music_muffled(false)
	sfx._process(0.35)
	sfx._is_web = prev_web
	sfx._web_audio_unlocked = prev_unlock

	sfx.stop_bgm()
	gs.music_volume = 0.85
	gs.sound_volume = 0.85

	if errors.is_empty():
		print("PHASE3_AUDIO_VERIFY=PASS")
		quit(0)
	else:
		for e in errors:
			printerr("FAIL: " + e)
		print("PHASE3_AUDIO_VERIFY=FAIL (%d errors)" % errors.size())
		quit(1)
