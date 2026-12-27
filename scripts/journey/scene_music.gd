class_name SceneMusic
extends RefCounted
## Each scene's own music, on this headset only. The place's own sounds play
## alone first, then the track fades in under them. Hallways and the lobby keep their own sounds only.
##
##   arrive in a scene    its sounds alone for the seconds its Journey row says, then the track over FADE_IN seconds
##   the track ends       its own ending plays out, then REST seconds without it, then it fades in again
##   leave the scene      the track fades out over FADE_OUT seconds
##   the class is paused  the track and the waiting both hold (Music.hold does the track)
##
## Levels: make tracks at -20 LUFS; VOLUME_DB then puts them about 3 dB under a place's background sound played at
## -8 dB, so music sits under the place, the calls and the voices.

const VOLUME_DB := -16.0    # -20 LUFS tracks heard at about -36
const FADE_IN := 8.0
const FADE_OUT := 4.0
const REST := 45.0          # the place alone between one play of the track and the next
const REST_CUE := "rest"    # no such file: Music ends the track instead of looping it, and goes quiet

var place := -1
var wait := -1.0            # seconds until the track starts (-1 none)
var playing := ""           # the track this headset is playing now

## The student is now in place `w`.
func at(w: int) -> void:
	if w == place:
		return
	place = w
	if playing != "":
		Music.stop(FADE_OUT)
		playing = ""
	wait = float(_music(w)[1]) if not _music(w).is_empty() else -1.0

## Every frame: counts down while the class runs, starts the track, and rests after each play of it.
func tick(delta: float, paused: bool) -> void:
	if paused or _music(place).is_empty():
		return
	if playing != "" and Music.inst and Music.inst.current != playing:
		playing = ""          # the track played to its end: the place alone for a while
		wait = REST
	if wait < 0.0:
		return
	wait -= delta
	if wait <= 0.0:
		wait = -1.0
		playing = track_of(place)
		if Music.inst:
			Music.inst.volume_db = VOLUME_DB
		Music.play(playing, FADE_IN, REST_CUE)

## A place's row in the Journey: ["track in assets/music/", seconds alone before it starts], or empty.
static func _music(w: int) -> Array:
	return Journey.row(w).get("music", [])

static func track_of(w: int) -> String:
	return str(_music(w)[0]) if not _music(w).is_empty() else ""
