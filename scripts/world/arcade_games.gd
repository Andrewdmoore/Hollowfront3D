class_name ArcadeGames
extends RefCounted
## The Gambit Lounge's cabinets (ArcadeWindow; docs/OUTPOST42.md "Things to do"): three little games, each a state you
## step() with the keys held and draw() into a rect -- plain logic, so tests can play them headless.
##   ASTEROID MINER  steer the miner left/right along the bottom; ore falls (catch it: +10), so do rocks (three hits
##                   and you're out); faster as you go
##   VOID RUNNER     run along the deck; jump (space) the crates and vents; the score is the distance; one hit ends it
##   DRONE DEFENSE   aim the turret (left/right), fire (space) at the drones coming down (+25); one that lands costs a
##                   life (three)
## High scores: a table of HIGH_SCORES per game per character (QuestLog.flags "arcade:<game>"), seeded with the
## regulars' (KSL's on top).

const GAMES := ["ASTEROID MINER", "VOID RUNNER", "DRONE DEFENSE"]
const HIGH_SCORES := 5
const SEED_SCORES := {
	"ASTEROID MINER": [["KSL", 900], ["NOV", 600], ["PIP", 400], ["RWE", 250], ["MRA", 120]],
	"VOID RUNNER": [["KSL", 1500], ["BEX", 1000], ["NOV", 700], ["PIP", 400], ["COL", 200]],
	"DRONE DEFENSE": [["KSL", 1200], ["VOS", 800], ["MRA", 500], ["RWE", 300], ["PIP", 150]],
}


static func make(game: String, seed_value := 0) -> Game:
	var g: Game
	match game:
		"VOID RUNNER":
			g = Runner.new()
		"DRONE DEFENSE":
			g = Defense.new()
		_:
			g = Miner.new()
	g.game = game
	g.rng.seed = seed_value if seed_value != 0 else randi()
	g.reset()
	return g


## The game's table: [[initials, score], ...] best first.
static func scores(game: String) -> Array:
	var t: Variant = QuestLog.instance().flags.get("arcade:" + game, null)
	return (t as Array).duplicate(true) if t is Array else (SEED_SCORES.get(game, []) as Array).duplicate(true)


## Puts `score` in the game's table if it makes it; the place (0 = top) or -1.
static func submit(game: String, initials: String, score: int) -> int:
	var t := scores(game)
	var place := -1
	for i in t.size():
		if score > int(t[i][1]):
			place = i
			break
	if place < 0 and t.size() < HIGH_SCORES:
		place = t.size()
	if place < 0:
		return -1
	t.insert(place, [initials.to_upper().left(3), score])
	QuestLog.instance().set_flag("arcade:" + game, t.slice(0, HIGH_SCORES))
	return place


## A game: step(dt, keys {left, right, action}) until over; score; draw(ci, rect).
class Game extends RefCounted:
	var game := ""
	var rng := RandomNumberGenerator.new()
	var score := 0
	var lives := 3
	var over := false
	var t := 0.0

	func reset() -> void:
		score = 0
		lives = 3
		over = false
		t = 0.0

	func step(_dt: float, _keys: Dictionary) -> void:
		pass

	func draw(_ci: CanvasItem, _r: Rect2) -> void:
		pass

	func hud(ci: CanvasItem, r: Rect2) -> void:
		var f := ThemeDB.fallback_font
		ci.draw_string(f, r.position + Vector2(12, 26), "SCORE %d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.4, 1.0, 0.9))
		ci.draw_string(f, r.position + Vector2(r.size.x - 140, 26), "LIVES %d" % lives, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.5, 0.7))
		if over:
			ci.draw_string(f, r.get_center() + Vector2(-110, 0), "GAME OVER", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1.0, 0.8, 0.3))


class Miner extends Game:
	var x := 0.5
	var things: Array = []            # [x, y, is_ore]
	var spawn := 0.0

	func reset() -> void:
		super.reset()
		x = 0.5
		things = []
		spawn = 0.5

	func step(dt: float, keys: Dictionary) -> void:
		if over:
			return
		t += dt
		var speed := 0.32 + t * 0.006
		x = clampf(x + (float(keys.get("right", false)) - float(keys.get("left", false))) * 0.8 * dt, 0.04, 0.96)
		spawn -= dt
		if spawn <= 0.0:
			spawn = maxf(0.28, 0.8 - t * 0.006)
			things.append([rng.randf_range(0.05, 0.95), 0.0, rng.randf() < 0.55])
		for th: Array in things:
			th[1] = float(th[1]) + speed * dt
		var keep: Array = []
		for th: Array in things:
			if float(th[1]) > 0.88 and float(th[1]) < 0.97 and absf(float(th[0]) - x) < 0.07:
				if th[2]:
					score += 10
				else:
					lives -= 1
					if lives <= 0:
						over = true
				continue
			if float(th[1]) < 1.05:
				keep.append(th)
		things = keep

	func draw(ci: CanvasItem, r: Rect2) -> void:
		for th: Array in things:
			var p := r.position + Vector2(float(th[0]) * r.size.x, float(th[1]) * r.size.y)
			if th[2]:
				ci.draw_circle(p, 9.0, Color(1.0, 0.8, 0.2))
			else:
				ci.draw_circle(p, 14.0, Color(0.55, 0.5, 0.5))
		var s := r.position + Vector2(x * r.size.x, r.size.y * 0.92)
		ci.draw_colored_polygon(PackedVector2Array([s + Vector2(0, -18), s + Vector2(-20, 12), s + Vector2(20, 12)]), Color(0.3, 0.9, 1.0))
		hud(ci, r)


class Runner extends Game:
	var y := 0.0                      # height off the deck (0..)
	var vy := 0.0
	var obstacles: Array = []         # [x, h]
	var spawn := 1.0
	const X := 0.2

	func reset() -> void:
		super.reset()
		lives = 1
		y = 0.0
		vy = 0.0
		obstacles = []
		spawn = 1.2

	func step(dt: float, keys: Dictionary) -> void:
		if over:
			return
		t += dt
		var speed := 0.45 + t * 0.01
		score = int(t * 10.0)
		if keys.get("action", false) and y <= 0.0:
			vy = 1.3
		vy -= 3.2 * dt
		y = maxf(0.0, y + vy * dt)
		if y <= 0.0:
			vy = 0.0
		spawn -= dt
		if spawn <= 0.0:
			spawn = rng.randf_range(0.9, 1.8) / (1.0 + t * 0.02)
			obstacles.append([1.05, rng.randf_range(0.08, 0.16)])
		var keep: Array = []
		for o: Array in obstacles:
			o[0] = float(o[0]) - speed * dt
			if absf(float(o[0]) - X) < 0.035 and y < float(o[1]):
				lives = 0
				over = true
			if float(o[0]) > -0.05:
				keep.append(o)
		obstacles = keep

	## Would a jump now clear the next obstacle? (tests: an autopilot)
	func next_gap() -> float:
		var best := INF
		for o: Array in obstacles:
			if float(o[0]) > X:
				best = minf(best, float(o[0]) - X)
		return best

	func draw(ci: CanvasItem, r: Rect2) -> void:
		var deck := r.position.y + r.size.y * 0.85
		ci.draw_line(Vector2(r.position.x, deck), Vector2(r.end.x, deck), Color(0.3, 0.9, 1.0), 2.0)
		for o: Array in obstacles:
			var w := r.size.x * 0.03
			var h := float(o[1]) * r.size.y
			ci.draw_rect(Rect2(r.position.x + float(o[0]) * r.size.x - w / 2, deck - h, w, h), Color(1.0, 0.45, 0.3))
		var p := Vector2(r.position.x + X * r.size.x, deck - y * r.size.y)
		ci.draw_rect(Rect2(p - Vector2(10, 34), Vector2(20, 34)), Color(0.4, 1.0, 0.6))
		hud(ci, r)


class Defense extends Game:
	var aim := 0.0                    # -1..1
	var shots: Array = []             # [x, y, vx, vy]
	var drones: Array = []            # [x, y]
	var spawn := 1.0
	var cool := 0.0

	func reset() -> void:
		super.reset()
		aim = 0.0
		shots = []
		drones = []
		spawn = 1.0

	func step(dt: float, keys: Dictionary) -> void:
		if over:
			return
		t += dt
		aim = clampf(aim + (float(keys.get("right", false)) - float(keys.get("left", false))) * 1.6 * dt, -1.0, 1.0)
		cool -= dt
		if keys.get("action", false) and cool <= 0.0:
			cool = 0.25
			var a := aim * 1.1
			shots.append([0.5, 0.9, sin(a) * 1.2, -cos(a) * 1.2])
		spawn -= dt
		if spawn <= 0.0:
			spawn = maxf(0.5, 1.6 - t * 0.012)
			drones.append([rng.randf_range(0.1, 0.9), 0.0])
		var fall := 0.08 + t * 0.002
		for d: Array in drones:
			d[1] = float(d[1]) + fall * dt
		for s: Array in shots:
			s[0] = float(s[0]) + float(s[2]) * dt
			s[1] = float(s[1]) + float(s[3]) * dt
		var live_d: Array = []
		for d: Array in drones:
			var hit := false
			for s: Array in shots:
				if Vector2(float(s[0]) - float(d[0]), float(s[1]) - float(d[1])).length() < 0.05:
					hit = true
					s[1] = -1.0
					break
			if hit:
				score += 25
			elif float(d[1]) >= 0.9:
				lives -= 1
				if lives <= 0:
					over = true
			else:
				live_d.append(d)
		drones = live_d
		shots = shots.filter(func(s: Array) -> bool: return float(s[1]) > 0.0 and float(s[0]) > 0.0 and float(s[0]) < 1.0)

	## The aim (-1..1) that points at drone d (tests: an autopilot).
	func aim_at(d: Array) -> float:
		return clampf(atan2(float(d[0]) - 0.5, 0.9 - float(d[1])) / 1.1, -1.0, 1.0)

	func draw(ci: CanvasItem, r: Rect2) -> void:
		for d: Array in drones:
			var p := r.position + Vector2(float(d[0]), float(d[1])) * r.size
			ci.draw_rect(Rect2(p - Vector2(14, 6), Vector2(28, 12)), Color(1.0, 0.4, 0.6))
		for s: Array in shots:
			ci.draw_circle(r.position + Vector2(float(s[0]), float(s[1])) * r.size, 4.0, Color(1.0, 1.0, 0.5))
		var base := r.position + Vector2(0.5, 0.92) * r.size
		ci.draw_circle(base, 18.0, Color(0.3, 0.9, 1.0))
		var a := aim * 1.1
		ci.draw_line(base, base + Vector2(sin(a), -cos(a)) * 40.0, Color(0.3, 0.9, 1.0), 6.0)
		hud(ci, r)
