# Throwing (shared foundation)

Open a hand while it is moving and the thing in it is thrown. Every headset flies it the same way and agrees where
it lands, so a class of 40 sees one block land in one spot.

## How it works

1. The thrower's headset measures the hand's speed over the last 0.08 s (`GrabHands`).
   Slower than `GrabSystem.THROW_MIN` (1 m/s): an ordinary drop, straight down, as before.
2. Soft speed cap (`GrabSystem.soft_speed`): up to 3 m/s as thrown, then a third of the rest, never past 4.5 m/s.
   A hard throw goes about 3 m, never across the gym.
3. Head guard: the flight is checked against every classmate's head (and the thrower's own after 0.35 s, for a toss
   straight up). If it would pass through one it is thrown slower until it falls short; if it still would, it just
   drops.
4. The headset sends `"drop" {id, f: [x, y, z, yaw], v: [vx, vy, vz]}`. Every machine runs `GrabSystem.fly` on the
   same numbers with the scene's own tables (`surface_at`): the arc, the gym's walls (a throw stops 0.25 m inside
   them and drops), the side of a table it flies into (it drops beside it), bounces.
5. While it flies it is in the class's state as `flying`. Anyone can catch it (a grab takes it out of the air).
   When class time reaches the end of the flight it lands: `placed`, then `on_drop` for the scene rules, as for
   any drop. So a rule like the starter example's basket count fires when it lands, not when it leaves
   the hand.

## What a scene can use

| Hook | Where | What it does |
| --- | --- | --- |
| `GrabSystem.set_landing(prefix, how, min_speed = 3.0, back = 4.0, floor_only = false)` | in the scene's `install_sim` | how things whose id starts with `prefix` land: `"stay"` (default), `"bounce"`, `"break"`, `"splat"` |
| `on_drop(seat, id, p)` on a SimSystem | rules | every landing, throw or drop, in log order (unchanged) |
| `grab.on_land` / signal `GrabSystem.landed(seat, id, p, speed, how)` | rules | every landing with how hard it hit (m/s) and what happened (`"break"`/`"splat"` only if it broke) |
| `Grabbable.throwable = false` | view | this thing only drops (a rope handle, a hose end that must stay where the hand opened) |
| signal `GrabHands.landed(thing, speed, mine)` | view | something came down in this headset's view: play a thump, a splash |
| signal `GrabHands.broke(thing, how, at, number)` | view | a `"break"`/`"splat"` thing broke at `at`, once on every headset: draw the pieces, play the crash. It is hidden until it is whole at home again |

`break` and `splat`: landing at `min_speed` or harder (and, with `floor_only`, on the floor rather than a table)
it lies broken at the spot for `back` seconds, can't be picked up, then is whole at home. A drop from waist height
lands at about 4 m/s, a drop off a table's edge about 2 m/s, a gentle set-down well under 1.

```gdscript
static func install_sim(sim: Sim) -> void:
	sim.add_system("kitchen", KitchenRules.new())
	GrabSystem.set_landing("kitchen_ball_", "bounce")
	GrabSystem.set_landing("kitchen_egg_", "splat", 2.0, 3.0, true)
```

```gdscript
static func install_player(player: Player, main: Node3D) -> void:
	var hands: GrabHands = main.get("grab")
	hands.broke.connect(func(t: Grabbable, how: String, at: Vector3, _n: int) -> void:
		if t.id.begins_with("kitchen_egg_"):
			_draw_egg_splat(at))
```

Rules stay deterministic: decide from `on_drop` / `on_land` only, never from the view's signals.

## Tests and film

- `tests/test_throw.gd`: 40 Sims fed one log of 43 throws agree on every landing, break and the whole state; the
  cap, walls, table sides, bounces, catching, the head guard, and a block lobbed into the starter's basket.
- `Game.install_sim` gives the GrabSystem the game's `surface_at`, so a flight meets the game's own tables.
  A game with scenes gives it the surface of the scene the class is in (`sim.scene`), never the one this headset
  draws, so every headset agrees.
