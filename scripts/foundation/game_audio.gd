class_name GameAudio
extends RefCounted
## The volume sliders on Core Launcher's Play tab, applied on this headset.
##
## game.json has two settings, "voice_volume" and "game_volume", each with choices v0 to v100 (percent). The SDK
## sends this headset its own values (and the current ones again after a reconnect); this turns them into bus
## gains. Volume is local presentation only: it never goes into the shared rules (Sim), so headsets may differ.
##
## The buses come from default_bus_layout.tres: Master (sub cut and a limiter)
## feeds Music, Ambience and Sfx, which duck a little under Voice, and Voice. Play spoken lines on VOICE and
## everything else on MUSIC, AMBIENCE or SFX, and both sliders work with no further code.

const VOICE := &"Voice"
const MUSIC := &"Music"
const AMBIENCE := &"Ambience"
const SFX := &"Sfx"
## The buses each Play-tab setting moves.
const SETTINGS := {
	"setting_voice_volume": [VOICE],
	"setting_game_volume": [MUSIC, AMBIENCE, SFX],
}

## Makes sure every bus exists (a project without the layout file still works), routed to Master.
static func ensure_buses() -> void:
	for bus in [MUSIC, AMBIENCE, SFX, VOICE]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")

## Called once by main.gd on every headset: listens for the Play tab's volume settings and applies the ones
## already set.
static func install() -> void:
	ensure_buses()
	if not Core.control.is_connected(apply_control):
		Core.control.connect(apply_control)
	for kind in Core.controls:
		apply_control(str(kind), str(Core.controls[kind]))

static func apply_control(kind: String, id: String, _catch_up := false) -> void:
	if not SETTINGS.has(kind):
		return
	if not id.begins_with("v") or not id.substr(1).is_valid_int():
		return
	var level := id.substr(1).to_int()
	if level < 0 or level > 100:
		return
	ensure_buses()
	for name: StringName in SETTINGS[kind]:
		var bus := AudioServer.get_bus_index(name)
		AudioServer.set_bus_mute(bus, level == 0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(level / 100.0) if level > 0 else -80.0)
