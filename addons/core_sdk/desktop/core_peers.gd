class_name CorePeers
extends Node3D
## Draws the other players in the session (real headsets and simulated ones) as CoreAvatars,
## from Core.peers_updated. Add one to your scene, or set Core.draw_peers = true, if your game
## doesn't draw other players itself. Positions are in the gym frame, so put this node where
## your XROrigin3D's tracking space is (usually at the scene origin).

## Show each player's first name over their head (one more draw call per player).
@export var show_names := true

var _avatars := {}   # player number -> CoreAvatar
var _labels := {}


func _ready() -> void:
	Core.peers_updated.connect(_on_peers)


static func color_for(player: int) -> Color:
	return Color.from_hsv(fposmod(player * 0.618034, 1.0), 0.55, 0.85)


func _on_peers(peers: Array) -> void:
	var seen := {}
	for p in peers:
		var n := int(p.get("player", 0))
		seen[n] = true
		var a: CoreAvatar = _avatars.get(n)
		if a == null:
			a = CoreAvatar.new().setup(color_for(n))
			add_child(a)
			_avatars[n] = a
			if show_names:
				var l := Label3D.new()
				l.text = str(p.get("name", ""))
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.pixel_size = 0.003
				l.no_depth_test = false
				l.modulate = Color(1, 1, 1, 0.9)
				add_child(l)
				_labels[n] = l
		var h: Array = p.get("head", [0, 1.6, 0, 0, 0])
		var hp := to_global(Vector3(h[0], h[1], h[2]))
		a.set_pose(hp, deg_to_rad(float(h[3])) + global_rotation.y, deg_to_rad(float(h[4])),
			_vec(p.get("l")), _vec(p.get("r")))
		if _labels.has(n):
			_labels[n].global_position = hp + Vector3(0, 0.32, 0)
	for n in _avatars.keys():
		if not seen.has(n):
			_avatars[n].queue_free()
			_avatars.erase(n)
			if _labels.has(n):
				_labels[n].queue_free()
				_labels.erase(n)


func _vec(v):
	if typeof(v) != TYPE_ARRAY or v.size() < 3:
		return null
	return to_global(Vector3(v[0], v[1], v[2]))


func count() -> int:
	return _avatars.size()
