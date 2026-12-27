extends SceneTree
## godot --headless --path . -s tests/test_voice.gd
## The guide trio, voices with subtitles and the music player: the three guides stand outside the play floor and
## refuse a spot on it, a line with no recording still shows its subtitle for as long as its words take, lines
## queue without cutting each other off, a "once" line plays once, a recording with old words isn't played, a guide
## talks while their line plays, long lines show in parts, narration off plays no recording, a second language shows
## its own words, and a music cue with no file is skipped quietly. Exits 1
## if anything fails.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _step(n: Node, secs: float) -> void:
	var t := 0.0
	while t < secs:
		n.call("_process", 0.05)
		t += 0.05

func _run() -> void:
	var guides_s: GDScript = load("res://scripts/foundation/guides.gd")
	var voice_s: GDScript = load("res://scripts/foundation/voice.gd")
	var subs_s: GDScript = load("res://scripts/foundation/subtitles.gd")
	var music_s: GDScript = load("res://scripts/foundation/music.gd")

	var voice: Node = voice_s.new()
	root.add_child(voice)
	voice_s.set("inst", voice)
	var subs: Node3D = subs_s.new()
	subs.set("voice", voice)
	root.add_child(subs)
	var g: Node3D = guides_s.call("install", root)
	await process_frame

	for who in ["leader", "scientist", "builder"]:
		var n: Node3D = guides_s.call("node", who)
		check(n != null and not bool(guides_s.call("on_floor", n.position)), "%s stands outside the play floor" % who)
		var anim := n.find_children("*", "AnimationPlayer", true, false)
		check(not anim.is_empty() and (anim[0] as AnimationPlayer).current_animation == "idle_breathing", "%s breathes (idle clip playing)" % who)
	check(not bool(guides_s.call("stand", "scientist", Vector3(0, 0, 0), 0.0)), "a guide can't be put on the play floor")
	check(bool(guides_s.call("stand", "scientist", Vector3(-7.2, 0, 0), 90.0)), "a guide can stand beside the gym")

	# a line with no recording: the subtitle shows its words, with the speaker's name, for as long as they take
	guides_s.call("say", "leader", "test_no_file", "Welcome, explorers. Stay inside the lines.")
	guides_s.call("say", "builder", "test_second", "Grab a block!")
	_step(voice, 0.1)
	subs.call("_process", 0.05)
	check(str(subs.get("shown")).begins_with("Welcome") and str(subs.get("who_shown")) == "The Leader", "the subtitle shows the line and who says it")
	g.call("_process", 0.05)
	var anim: AnimationPlayer = (guides_s.call("node", "leader") as Node3D).find_children("*", "AnimationPlayer", true, false)[0]
	check(anim.current_animation == "talk", "The Leader talks while his line plays")
	check((voice.get("said") as Array) == ["test_no_file"], "the second line waits for the first")
	_step(voice, 4.0)
	check((voice.get("said") as Array) == ["test_no_file", "test_second"], "then it plays")
	_step(voice, 3.0)
	g.call("_process", 0.05)
	check(anim.current_animation == "idle_breathing", "The Leader goes back to idle after")

	# once
	check(bool(voice_s.call("say_once", {"id": "test_once", "who": "scientist", "text": "Once."})), "a once line plays the first time")
	_step(voice, 3.0)
	check(not bool(voice_s.call("say_once", {"id": "test_once", "who": "scientist", "text": "Once."})), "and not again")

	# a recording made with other words isn't played (tools/make_voices.py's manifest): the subtitle shows alone
	voice_s.set("_manifest", {"": {}, "test_changed": {"text": "The old words."}})
	check(str(voice.call("_path", {"id": "test_changed", "text": "The new words."})) == "", "a recording with old words isn't played")
	check(str(voice.call("_path", {"id": "test_changed", "text": "The old words."})).ends_with("test_changed.ogg"), "a recording with the same words is")
	check(str(voice.call("_path", {"id": "test_hand_made", "text": "Hi."})).ends_with("test_hand_made.ogg"), "a recording the manifest doesn't list is played as it is")
	# the Play tab's Narration off: subtitles only; a second language: its words, the game's own where it has none
	voice_s.set("narration", false)
	check(str(voice.call("_path", {"id": "test_hand_made", "text": "Hi."})) == "", "narration off: no recording is played")
	voice_s.set("narration", true)
	voice_s.set("language", "xx")
	(voice_s.get("_texts") as Dictionary)["xx"] = {"test_hand_made": "Salut."}
	check(str(voice_s.call("words_of", {"id": "test_hand_made", "text": "Hi."})) == "Salut.", "a second language shows its own words")
	check(str(voice_s.call("words_of", {"id": "other", "text": "Hi."})) == "Hi.", "and the game's own where it has none yet")
	voice_s.set("language", "")
	voice_s.set("_manifest", {})

	# a long line in parts
	var parts: Array = subs_s.call("split_parts", "This is the first sentence of a long line, and it keeps going for a while. This is the second sentence, which also takes some room. And a third one to finish.")
	check(parts.size() >= 2, "a long line shows in parts (%d)" % parts.size())

	# music: a cue with no file is skipped quietly
	var music: Node = music_s.new()
	root.add_child(music)
	music.call("cue", "no_such_cue")
	check(str(music.get("current")) == "", "a music cue with no file is skipped quietly")

	g.queue_free()
	voice.queue_free()
	subs.queue_free()
	music.queue_free()
	await process_frame
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
