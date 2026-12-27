class_name SpectatorRecord
extends RefCounted
## The spectator screen's memory of the session, for the highlights reel (docs/spectator.md, "The highlights reel"):
## everyone's head and hands ten times a second by seat (packed, 31 bytes a student), every state message (compressed),
## and what happened when (SpectatorEvents). Kept in this machine's memory only: no file holds it, and no name is in
## it (the reel adds first names from the session as it films). About 45 MB an hour for a class of 40.
##
## Times are the spectator's own clock (SpectatorView's), in seconds.

const SNAP_EVERY := 0.1       # seconds between kept snapshots
const MAX_S := 3.0 * 3600.0   # a session longer than this keeps only its last MAX_S seconds
const BYTES := 31

var snaps: Array = []         # [t, PackedByteArray]
var states: Array = []        # [t, PackedByteArray (compressed var_to_bytes)]
var events: Array = []        # [t, event Dictionary]
var _last_snap := -1e9

func add_snapshot(t: float, players: Array) -> void:
	if t - _last_snap < SNAP_EVERY - 0.001:
		return
	_last_snap = t
	snaps.append([t, pack(players)])
	_trim(t)

func add_state(t: float, st: Dictionary) -> void:
	var raw := var_to_bytes(st)
	states.append([t, raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size()])

func add_event(t: float, e: Dictionary) -> void:
	events.append([t, e])

func state_at(i: int) -> Dictionary:
	var e: Array = states[i]
	return bytes_to_var((e[1] as PackedByteArray).decompress(int(e[2]), FileAccess.COMPRESSION_ZSTD))

func duration() -> float:
	return float(snaps[snaps.size() - 1][0]) - float(snaps[0][0]) if snaps.size() > 1 else 0.0

## The last entry at or before t in a list of [t, ...] (-1 when none).
static func index_at(list: Array, t: float) -> int:
	var lo := 0
	var hi := list.size() - 1
	var best := -1
	while lo <= hi:
		var mid := (lo + hi) / 2
		if float(list[mid][0]) <= t:
			best = mid
			lo = mid + 1
		else:
			hi = mid - 1
	return best

func _trim(t: float) -> void:
	while snaps.size() > 0 and t - float(snaps[0][0]) > MAX_S:
		snaps.pop_front()
	while states.size() > 1 and t - float(states[1][0]) > MAX_S:
		states.pop_front()
	while events.size() > 0 and t - float(events[0][0]) > MAX_S:
		events.pop_front()

## Everyone's head and hands, as Net.unpack_snapshot gives them, in BYTES a student (centimetres, a quaternion in
## 16-bit parts). Pure (tested).
static func pack(players: Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(players.size() * BYTES)
	var o := 0
	for p in players:
		b.encode_u16(o, int(p.seat))
		var aim := PoseAim.pack(p.get("aim", Vector3.ZERO))     # its top bits share the first byte with what each hand holds
		b[o + 2] = (int(p.get("hold", 0)) & 3) | ((aim >> 16) << 2)
		_put_v(b, o + 3, p.head)
		var q: Quaternion = (p.hq as Quaternion).normalized()
		b.encode_s16(o + 9, roundi(q.x * 32767.0)); b.encode_s16(o + 11, roundi(q.y * 32767.0))
		b.encode_s16(o + 13, roundi(q.z * 32767.0)); b.encode_s16(o + 15, roundi(q.w * 32767.0))
		_put_v(b, o + 17, p.get("lh", Vector3.ZERO))
		_put_v(b, o + 23, p.get("rh", Vector3.ZERO))
		b.encode_u16(o + 29, aim & 0xFFFF)
		o += BYTES
	return b

static func unpack(b: PackedByteArray) -> Array:
	var out := []
	for o in range(0, b.size() - BYTES + 1, BYTES):
		var q := Quaternion(b.decode_s16(o + 9) / 32767.0, b.decode_s16(o + 11) / 32767.0, b.decode_s16(o + 13) / 32767.0,
			b.decode_s16(o + 15) / 32767.0).normalized()
		out.append({"seat": b.decode_u16(o), "color": 0, "bot": false, "hold": b[o + 2] & 3, "head": _get_v(b, o + 3), "hq": q,
			"lh": _get_v(b, o + 17), "rh": _get_v(b, o + 23), "talk": 0.0,
			"aim": PoseAim.unpack(((b[o + 2] >> 2) << 16) | b.decode_u16(o + 29))})
	return out

static func _put_v(b: PackedByteArray, o: int, v: Vector3) -> void:
	b.encode_s16(o, clampi(roundi(v.x * 100.0), -32767, 32767))
	b.encode_s16(o + 2, clampi(roundi(v.y * 100.0), -32767, 32767))
	b.encode_s16(o + 4, clampi(roundi(v.z * 100.0), -32767, 32767))

static func _get_v(b: PackedByteArray, o: int) -> Vector3:
	return Vector3(b.decode_s16(o), b.decode_s16(o + 2), b.decode_s16(o + 4)) * 0.01
