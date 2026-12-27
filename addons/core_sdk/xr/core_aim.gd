class_name CoreAim
## Where a controller points, for laser pointers and anything else aimed with a hand.
##
## Games usually put their XRController3D on the "grip" pose (so a hand model sits right), but the
## grip pose's -Z runs along the handle, and each controller's handle is angled differently: on a
## Quest 2 Touch controller a ray along grip -Z points almost straight up, on a Pico 4 it is close
## to forward. The OpenXR "aim" pose is the runtime's own pointing ray for that exact controller,
## so using it makes pointers right on every headset without per-device offsets.

## Global transform of the controller's aim pose; -Z is the pointing direction. Falls back to the
## node's own transform when the runtime gives no aim pose (or no tracking this frame).
static func of(c: XRController3D) -> Transform3D:
	if c.pose == &"aim":
		return c.global_transform
	var tracker := XRServer.get_tracker(c.tracker) as XRPositionalTracker
	var origin := c.get_parent() as Node3D
	if tracker and origin:
		var p := tracker.get_pose(&"aim")
		if p and p.has_tracking_data:
			return origin.global_transform * p.get_adjusted_transform()
	return c.global_transform
