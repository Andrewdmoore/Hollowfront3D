extends SceneTree
## Outpost-42's things to do (docs/OUTPOST42.md "Things to do"), headless, in the game scene with the city made (not
## flown to: the games and the board don't need it streamed):
##   arcade      each of the three cabinets' games plays (an autopilot scores, a game ends), its high-score table
##               takes a good score (saved per character) and not a bad one; a cabinet's F opens its game
##   holo-cards  dealing takes the stake; a bust loses it, a win pays double, a tie gives it back; can't bet broke
##   drone race  a bet only while betting's open; the race's winner is the fastest finish; a winning bet pays the odds
##   food        the bar's and the diner's food and drink give their small buff (one food, one drink at a time); a toy
##   odd-jobs    the board has today's four jobs, the same all day, new ones tomorrow; taking one puts its spot in the
##               city (and on the map); its steps in order; done pays Credits and reputation; a calm-down needs the
##               right word; a new day clears the board
##   stories     the three neighbours' stories start at their giver, go step by step, pay at the end, once
## Run: godot --headless --path . -s res://tools/verify_city_games.gd     (exit 1 on a FAIL)

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true
var _scene: Node3D
var _city: Outpost42City
var _ql: QuestLog


func _initialize() -> void:
	if not TestEnv.start(self, "verify_city_games"):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[games]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(20)
	_ql = QuestLog.instance()
	_city = Outpost42City.instance(self)
	await _frames(5)
	_arcade()
	await _arcade_window()
	_holo_cards()
	_race()
	_food()
	await _jobs()
	_stories()
	print("[games] %s" % ("ALL OK" if _ok else "FAILED"))
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ the arcade

func _arcade() -> void:
	print("[games] arcade")
	_check(ArcadeGames.GAMES.size() == 3, "three cabinet games: %s" % ", ".join(ArcadeGames.GAMES))
	# ASTEROID MINER: an autopilot that chases ore and dodges rocks scores, and the game ends when the lives are gone
	var g: ArcadeGames.Miner = ArcadeGames.make("ASTEROID MINER", 42)
	var t := 0.0
	while not g.over and t < 240.0:
		var target := g.x
		var best := INF
		for th: Array in g.things:
			if th[2] and float(th[1]) < 0.9 and 0.9 - float(th[1]) < best:
				best = 0.9 - float(th[1])
				target = float(th[0])
		g.step(1.0 / 30.0, {"left": target < g.x - 0.02, "right": target > g.x + 0.02})
		t += 1.0 / 30.0
	_check(g.score >= 100, "ASTEROID MINER: catching ore scores (%d in %.0f s)" % [g.score, t])
	var idle: ArcadeGames.Miner = ArcadeGames.make("ASTEROID MINER", 7)
	for i in 30 * 200:
		idle.step(1.0 / 30.0, {})
		if idle.over:
			break
	_check(idle.over and idle.lives <= 0, "ASTEROID MINER: standing still, the rocks end it")
	# VOID RUNNER: jumping in time runs on; never jumping hits the first crate
	var r: ArcadeGames.Runner = ArcadeGames.make("VOID RUNNER", 5)
	for i in 30 * 30:
		r.step(1.0 / 30.0, {"action": r.next_gap() < 0.13})
		if r.over:
			break
	var lazy: ArcadeGames.Runner = ArcadeGames.make("VOID RUNNER", 5)
	for i in 30 * 30:
		lazy.step(1.0 / 30.0, {})
		if lazy.over:
			break
	_check(r.score > lazy.score and lazy.over, "VOID RUNNER: jumping the crates runs further (%d) than never jumping (%d, out)" % [r.score, lazy.score])
	# DRONE DEFENSE: aiming at the lowest drone and firing shoots them down
	var d: ArcadeGames.Defense = ArcadeGames.make("DRONE DEFENSE", 9)
	for i in 30 * 60:
		var low: Array = []
		for dr: Array in d.drones:
			if low.is_empty() or float(dr[1]) > float(low[1]):
				low = dr
		var want := d.aim_at(low) if not low.is_empty() else 0.0
		d.step(1.0 / 30.0, {"left": want < d.aim - 0.03, "right": want > d.aim + 0.03, "action": absf(want - d.aim) < 0.08})
		if d.over:
			break
	_check(d.score >= 250, "DRONE DEFENSE: shooting the drones scores (%d)" % d.score)
	# high scores
	_ql.flags.erase("arcade:VOID RUNNER")
	var table := ArcadeGames.scores("VOID RUNNER")
	_check(table.size() == ArcadeGames.HIGH_SCORES and String(table[0][0]) == "KSL", "the table starts with the regulars, KSL on top")
	_check(ArcadeGames.submit("VOID RUNNER", "test", 10) == -1, "a score below the table doesn't go in")
	var place := ArcadeGames.submit("VOID RUNNER", "Tess", 99999)
	table = ArcadeGames.scores("VOID RUNNER")
	_check(place == 0 and String(table[0][0]) == "TES" and int(table[0][1]) == 99999 and table.size() == ArcadeGames.HIGH_SCORES,
		"a top score goes in first, three initials, the table still five long")
	_check(_ql.flags.has("arcade:VOID RUNNER"), "and it's saved with the character")


func _arcade_window() -> void:
	var cabs := _city.marker_names("Arcade_Cabinet_")
	_check(cabs.size() >= 3, "%d cabinets in the Gambit Lounge" % cabs.size())
	var p: Node = _city.get_node_or_null("Panel_" + cabs[0]) if not cabs.is_empty() else null
	if p == null:
		_check(false, "a cabinet's F panel")
		return
	p.interact()
	await _frames(2)
	var w := ArcadeWindow.instance()
	_check(w.is_open() and w.game != null and w.game_name in ArcadeGames.GAMES, "F at a cabinet opens its game (%s)" % w.game_name)
	w.keys_override = {}
	for i in 30:
		await process_frame
	_check(w.game.t > 0.0, "the game runs while it's open")
	_check(w.find_child("HighScores", true, false).get_child_count() >= 1, "its high-score table beside it")
	w.close()
	w.keys_override = null


# ------------------------------------------------------------------ holo-cards

func _holo_cards() -> void:
	print("[games] holo-cards")
	_ql.credits = 100
	var h := HoloCards.new()
	_check(h.deal(10, 1) and _ql.credits == 90 and h.you.size() == 2 and h.dealer.size() == 2, "dealing takes the stake (100 -> %d), two cards each" % _ql.credits)
	# hit to bust: lost, nothing back
	var guard := 0
	while h.state == "yours" and guard < 20:
		h.hit()
		guard += 1
	_check((h.state == "lost" and HoloCards.total(h.you) > HoloCards.TARGET and _ql.credits == 90) or h.state == "blackjack",
		"drawing past 21 busts: the stake's gone (%s at %d)" % [h.state, HoloCards.total(h.you)])
	# find a seed that wins on standing, and one that ties, to check the payouts
	var won := false
	var pushed := false
	for s in range(2, 400):
		var t := HoloCards.new()
		_ql.credits = 100
		t.deal(10, s)
		if t.state != "yours":
			continue
		t.stand()
		if t.state == "won" and not won:
			won = _ql.credits == 110
			_check(won, "a win pays double (100 -> %d)" % _ql.credits)
		elif t.state == "push" and not pushed:
			pushed = _ql.credits == 100
			_check(pushed, "a tie gives the stake back (100 -> %d)" % _ql.credits)
		if won and pushed:
			break
	_check(won, "some deal wins standing")
	_ql.credits = 3
	_check(not HoloCards.new().deal(5), "no seat without the stake")
	_ql.credits = 100
	# the dealer never stops short of 17
	var t2 := HoloCards.new()
	t2.deal(5, 77)
	if t2.state == "yours":
		t2.stand()
	_check(HoloCards.total(t2.dealer) >= HoloCards.DEALER_STANDS or t2.state == "blackjack", "the dealer draws to 17 (%d)" % HoloCards.total(t2.dealer))
	_check(_city.marker_names("HoloCard_Table_").size() == 4 and _city.get_node_or_null("Panel_HoloCard_Table_1") != null, "four holo-card tables, F to sit in")


# ------------------------------------------------------------------ drone races

func _race() -> void:
	print("[games] drone races")
	var race: DroneRace = _city.get_node_or_null("DroneRace")
	_check(race != null and race.terminal != null and race.nodes.size() == 4, "the Concourse's race: four drones and a betting terminal")
	if race == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var t := DroneRace.race_result(rng)
	var w := DroneRace.winner_of(t)
	_check(t.size() == 4 and float(t[w]) == t.min(), "the winner is the fastest finish (%s in %.1f s)" % [DroneRace.DRONES[w][0], float(t[w])])
	_ql.credits = 100
	race.racing = false
	race.t_next = 60.0
	race.bet = {}
	# bet on the drone a seed makes win
	var seed_value := 11
	rng.seed = seed_value
	var win := DroneRace.winner_of(DroneRace.race_result(rng))
	_check(race.place_bet(win, 10) and _ql.credits == 90, "a bet while betting's open takes the stake")
	_check(not race.place_bet((win + 1) % 4, 10), "one bet a race")
	race.start_race(seed_value)
	_check(not race.betting_open(), "no bets once they're off")
	race.finish_race()
	var pays := 10 * int(DroneRace.DRONES[win][3])
	_check(race.last_winner == win and _ql.credits == 90 + pays, "the winner's bet pays %d to 1 (%d Credits now)" % [int(DroneRace.DRONES[win][3]), _ql.credits])
	race.t_next = 60.0
	race.place_bet((win + 1) % 4, 10)
	race.start_race(seed_value)
	race.finish_race()
	_check(_ql.credits == 80 + pays, "a losing bet pays nothing")
	race.t_next = 5.0
	_check(not race.betting_open(), "betting closes %d s before the start" % int(DroneRace.BET_CLOSE))


# ------------------------------------------------------------------ food and drink

func _food() -> void:
	print("[games] food and drink")
	var player: Node = _scene.get_node_or_null("TestPlayer3D")
	if player == null or player.get("abilities") == null:
		_check(false, "a player to feed")
		return
	var ab = player.abilities
	ab.buffs.clear()
	_check(CityFood.apply("Astro Burger", player), "the diner's Astro Burger gives a buff")
	_check(ab.buffs.size() == 1 and String(ab.buffs[0].ability.ability_name) == "Well Fed: Astro Burger"
		and int(ab.buffs[0].ability.stat_bonus.get("vitality", 0)) > 0, "Well Fed: +Vitality")
	CityFood.apply("Noodle Bowl", player)
	_check(ab.buffs.size() == 1 and String(ab.buffs[0].ability.ability_name) == "Well Fed: Noodle Bowl", "a second food replaces the first")
	CityFood.apply("Orbital Lager", player)
	_check(ab.buffs.size() == 2, "a drink's buff sits beside the food's")
	var inv := Inventory.new()
	inv.slots.resize(4)
	inv.slots[0] = Item.create_consumable("synth_sake")
	_check(inv.use_item(0, player) and ab.buffs.any(func(b: Dictionary) -> bool: return String(b.ability.ability_name) == "Warm Inside"),
		"drinking Synth-Sake from the bags (full health too) gives Warm Inside")
	inv.slots[1] = Item.create_consumable("holo_ink")
	_check(inv.use_item(1, player) and ab.buffs.any(func(b: Dictionary) -> bool: return String(b.ability.ability_name) == "Holo-Ink"),
		"a Holo-Ink Tattoo: its cosmetic aura")
	ab.buffs.clear()


# ------------------------------------------------------------------ odd-jobs

func _jobs() -> void:
	print("[games] odd-jobs board")
	var jobs: CityJobs = _city.get_node_or_null("CityJobs")
	_check(jobs != null, "the city's odd-jobs (CityJobs)")
	if jobs == null:
		return
	QuestLog.day_override = 20000
	_ql.flags.erase("jobs_day")
	var board := jobs.board()
	var kinds := board.map(func(j: Dictionary) -> String: return String(j.kind))
	_check(board.size() == CityJobs.JOBS_PER_DAY and kinds.has("delivery") and kinds.has("fix") and kinds.has("find") and kinds.has("calm"),
		"today's board: %d jobs (%s)" % [board.size(), ", ".join(kinds)])
	var ids := board.map(func(j: Dictionary) -> String: return String(j.id))
	_check(jobs.board().map(func(j: Dictionary) -> String: return String(j.id)) == ids, "the same jobs all day")
	var no_spot := board.filter(func(j: Dictionary) -> bool:
		return (j.steps as Array).is_empty() or (j.steps as Array).any(func(s: Dictionary) -> bool: return s.at == Vector3.INF))
	_check(no_spot.is_empty(), "every step of every job has its place in the city")
	# a delivery: take it, its spot appears; the steps in order; done pays
	var del: Dictionary = board.filter(func(j: Dictionary) -> bool: return j.kind == "delivery")[0]
	var c0 := _ql.credits
	var r0 := CityJobs.rep()
	_check(jobs.take(String(del.id)) and not jobs.take(String(del.id)), "taking a job (once)")
	await _frames(2)
	var spots := jobs.active_spots()
	_check(spots.size() >= 1 and spots.any(func(s: Dictionary) -> bool: return String(s.label) == "Collect the parcel"),
		"its first step's spot is out in the city: \"%s\"" % (spots[0].label if not spots.is_empty() else "none"))
	var marks := MapMarkers.city_marks(_city).filter(func(m: Dictionary) -> bool: return m.kind == "job")
	_check(not marks.is_empty(), "and on the maps (%d job marks)" % marks.size())
	_check(not jobs.do_step(String(del.id), 1), "steps go in order (no handing over before collecting)")
	_check(jobs.do_step(String(del.id), 0) and jobs.do_step(String(del.id), 1), "collect, then hand over")
	_check(jobs.step_of(jobs.job(String(del.id))) == -2 and _ql.credits == c0 + int(del.credits) and CityJobs.rep() == r0 + int(del.rep),
		"done: +%d Credits, +%d reputation (%s)" % [int(del.credits), int(del.rep), CityJobs.rank()])
	# calm: the wrong word doesn't do it, the right one does
	var calm: Dictionary = board.filter(func(j: Dictionary) -> bool: return j.kind == "calm")[0]
	jobs.take(String(calm.id))
	_check(not jobs.do_step(String(calm.id), 0, 0) and jobs.do_step(String(calm.id), 0, 1), "a dispute needs the right word")
	# the F at a spot does the step
	var fix: Dictionary = board.filter(func(j: Dictionary) -> bool: return j.kind == "fix")[0]
	jobs.take(String(fix.id))
	await _frames(2)
	var sp: Node = _city.get_node_or_null("JobSpot_job_" + String(fix.id))
	_check(sp != null and sp.is_in_group(&"interactable"), "the terminal's spot is an F-interactable")
	if sp:
		sp.interact()
	_check(jobs.step_of(jobs.job(String(fix.id))) == -2, "F at it resets the terminal: done")
	await _frames(2)
	_check(_city.get_node_or_null("JobSpot_job_" + String(fix.id)) == null or (_city.get_node("JobSpot_job_" + String(fix.id)) as Node).is_queued_for_deletion(),
		"a done job's spot goes")
	# tomorrow
	QuestLog.day_override = 20001
	var b2 := jobs.board()
	_check(b2.map(func(j: Dictionary) -> String: return String(j.id)) != ids and b2.all(func(j: Dictionary) -> bool: return String(j.state) == ""),
		"a new day: new jobs, none taken")
	QuestLog.day_override = -1
	# the window
	var w := JobsWindow.instance()
	w.open()
	await _frames(2)
	_check(w.is_open() and w.find_child("Jobs", true, false).get_child_count() >= CityJobs.JOBS_PER_DAY + 1 and String((w.find_child("Reputation", true, false) as Label).text).contains("REPUTATION"),
		"the board's window: today's jobs, your reputation")
	w.close()
	_check(_city.marker_names("NoticeBoard_").size() == 4, "a board on every spoke (4)")


func _stories() -> void:
	print("[games] neighbours' stories")
	var jobs: CityJobs = _city.get_node_or_null("CityJobs")
	if jobs == null:
		return
	var ids: Array = jobs.stories().keys()
	_check(ids.size() == 3, "three side stories: %s" % ", ".join(ids))
	for id: String in ids:
		_ql.flags.erase("story:" + id)
		var g := jobs.giver(id)
		var steps: Array = jobs.stories()[id].steps
		var where := []
		for i in steps.size():
			where.append(jobs.story_spot(id, i))
		_check(not g.is_empty() and not where.has(Vector3.INF), "%s: a giver (%s) and a place for every step" % [jobs.stories()[id].title, g.get("marker", "none")])
	var id0 := String(ids[0])
	var c0 := _ql.credits
	var n := (jobs.stories()[id0].steps as Array).size()
	for i in n + 1:
		jobs.story_do(id0)
	_check(jobs.story_step(id0) == -2 and _ql.credits == c0 + int(jobs.stories()[id0].credits), "%s: start, %d steps, done and paid" % [id0, n])
	_check(not jobs.story_do(id0), "once per character")
