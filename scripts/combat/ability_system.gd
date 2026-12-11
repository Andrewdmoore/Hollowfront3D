class_name AbilitySystem
extends Node
## Abilities + auto-attack for one caster (ported from the 2D ability_system.gd; in 2D an autoload for the local
## player, here a child of the caster):
##  - the class abilities it has learned (PlayerStats.class_abilities(): level-1 first ranks from the start, the rest
##    bought from the class trainer, QuestLog.knows()), every Classic rank a separate Ability sharing its name and
##    cooldown (find_ability(): the highest learned; a newly learned rank replaces the one before it on the bar; lower
##    ranks stay castable), plus the spec abilities it has learned (refresh_known(): an invested spec's baseline,
##    ability talents, trainer abilities of invested specs); 9 bar slots (keys 1-9) holding any learned ability,
##    arranged by dragging from the spellbook; the layout is saved per class (QuestLog.bar_layout_for(): names, a rank
##    key for a lower rank)
##  - talents (Talents, data/talents.json): effective() is an ability with its talent enhancements applied (A:<name>:
##    <field> effects, global cost / DoT / control effects); damage, healing, crit, damage reduction, threat, attack
##    speed and the special talents (bleeds, marks, Exposed Weakness, Momentum, Rush Synergy, Plasma Cascade, Second
##    Wind, Bloodlust, Contagious / Epidemic, Soul Harvest, Symbiotic Link, Inspiration...) are read from mods()
##  - cooldowns (per ability, so moving it on the bar doesn't reset them; `cooldowns` mirrors them per slot), a 1 s
##    global cooldown (GCD) after every ability, costs in the class resource
##  - cast times: a cast bar runs first; taking damage, moving or pressing another ability key interrupts it (no
##    effect, cost or cooldown, but the GCD stays spent, as 2D); the target is re-checked when it lands
##  - damage with stat scaling (+1% per point of the ability's scaling stat), crits (Reflex / 500 + buffs, x1.8),
##    execute / hard-CC bonuses, bonus threat, slow / root / freeze riders on the target (EnemyDrone), dashes
##    (dash_to_target), pulls (pull_to_caster), taunts (taunt_radius), piercing shots (pierce) and marks
##  - the DoT engine: ticking damage-over-time effects (refresh on recast, stacks up to max_stacks, "ramp" and "drain"
##    subtypes, spread to a nearby enemy when the target dies -- to every enemy near it with Epidemic / Pandemic),
##    Outbreak (dot_detonate: a burst per DoT on the target, then they spread) and Pandemic (dot_pandemic)
##  - area damage (around the caster or the target, every enemy in aoe_radius, each with its own crit roll), traps
##    (Web Mine: armed after arm_delay, springs when an enemy comes within aoe_radius)
##  - heals, the heal-over-time engine (HoTs tick on their target), absorb shields (AbsorbShield on the target) and
##    chain_heal (Salvation: you and every ally within aoe_radius), on "ally" targets: the selected friendly target if
##    it has health (NPCs, future party members), else the caster; healing makes every enemy fighting the healed target
##    hate the healer for half the amount healed (2D heal threat)
##  - buffs (crit chance, move speed, damage reduction, attack speed) with timers, on the caster or an ally with its own
##    AbilitySystem, and Holo-Decoy-style aggro drops
##  - WoW-style auto-attack with the equipped weapon (QuestLog.gear primary_weapon): its damage range every
##    weapon_speed seconds, scaled by the class's auto_attack_scaling (main attribute). The general "Attack" ability
##    (type auto_attack) toggles it on the current target, a right-click on an enemy starts it, and attacks that aren't
##    spells (effect_source weapon_muzzle / self: gun shots, Crush, Plasma Bash, Shockwave) start it if it's off. Out
##    of range / no line of sight warns once and keeps trying. A cast bar pauses a ranged weapon's swing timer until it
##    ends; a melee swing timer keeps running but the swing waits for the cast. Moving doesn't stop it.
##  - secondary stats (PlayerStats, from gear): Healing Power adds to heals, HoT ticks and absorb shields; Potency to
##    tech / spell damage (DoT ticks and cast_hand damage); Haste shortens casts, the auto-attack interval, DoT / HoT
##    tick intervals and the GCD (down to secondary_stats.gcd_floor); Critical Strike adds crit chance (damage and
##    heals); Relic effects: echo (auto-attacks may strike twice), siphon (damage heals you), bulwark (stronger heals /
##    shields), overclock (cast-bar abilities refund part of their cost)
## A caster that isn't the player (an AI companion: Companion) brings its own: combat_target() (whom it fights or heals,
## instead of the player's Targeting selection), equipped_weapon() (instead of QuestLog.gear's), knows_ability(a)
## (what it has learned, instead of QuestLog's training), and `persist_layout` off (its bar isn't saved).
## The caster provides: stats (PlayerStats), resource (ResourcePool), global_position, muzzle_position(),
## on_shot(target, is_ability, color, animation, effect_source), on_support(target, color, animation, effect_source)
## (effect_source: the ability's weapon_muzzle / cast_hand / self), get_rid(); optionally health / max_health /
## heal() / shield (the talents' health-based effects).

signal combat_warning(text: String)
signal cooldowns_changed
## The bar's abilities changed (drag from the spellbook, swap, clear, class load, talents / training).
signal bar_changed
signal cast_started(ability: Ability)
signal cast_finished(ability: Ability)
signal cast_interrupted(ability: Ability, reason: String)
## A buff started or ran out (buff bar).
signal buffs_changed

const SLOT_COUNT := 9
const DEFAULT_SPREAD := 0.15
## Ability types whose amounts Healing Power adds to.
const HEAL_TYPES: Array[String] = ["heal", "heal_over_time", "absorb_shield", "chain_heal"]
## Ability types that deal damage (Potency adds to the tech ones: Ability.is_tech()).
const DAMAGE_TYPES: Array[String] = ["damage", "aoe_damage", "damage_over_time", "dot_detonate", "trap"]
const GCD_DURATION := 1.0
const CRIT_MULTIPLIER := 1.8
const WORLD_LAYER := 1
## Enemies that lost the caster to a Holo-Decoy don't pick it back up for this long (they chase the decoy).
const DECOY_IGNORE := 4.0
## Healing makes enemies fighting the healed target add this fraction of the amount healed as threat on the healer.
const HEAL_THREAT_RATIO := 0.5
const IMPLEMENTED_TYPES: Array[String] = ["damage", "aoe_damage", "damage_over_time", "heal", "heal_over_time",
	"absorb_shield", "buff", "escape", "auto_attack", "trap", "chain_heal", "dot_detonate", "dot_pandemic", "charge",
	"debuff", "aoe_debuff", "movement", "cleanse", "revive", "create_item", "restore"]
## Pierce: enemies within this distance of the shot's line are hit.
const PIERCE_WIDTH := 1.5
## Marks (Marked Prey, Perfect Shot): most stacks, seconds they last.
const MARK_MAX := 5
const MARK_TIME := 8.0
const VULN_TIME := 6.0
## Momentum counts while the caster moves faster than this (m/s).
const MOVING_SPEED := 1.0
## Deadeye: targets farther than this (m).
const FAR_RANGE := 20.0
## Contagious spreads to the nearest enemy within this (m); Epidemic / Pandemic to every enemy within EPIDEMIC_RADIUS.
const CONTAGION_RADIUS := 16.0
const EPIDEMIC_RADIUS := 10.0
## Bloodlust: seconds a stack lasts, most stacks.
const BLOODLUST_TIME := 10.0
const BLOODLUST_MAX := 3
const SECOND_WIND_EVERY := 2.0
const SECOND_WIND_BELOW := 0.35
const DECOY_SLOW_RADIUS := 8.0
## Plasma Cascade's extra targets take this share of the hit.
const PLASMA_CASCADE_SHARE := 0.5
## Counterstrike-style abilities (requires_avoid) can be used this long after a dodge or block.
const AVOID_WINDOW := 5.0
## Party buffs reach party members this close (m).
const PARTY_RANGE := 40.0
## Cleave's extra targets: enemies this close to the target (m).
const CLEAVE_RADIUS := 5.0
## Knocked-back enemies are dazed (frozen) this long.
const KNOCKBACK_DAZE := 0.6

var caster  # the caster node (dynamic: stats, resource, muzzle_position(), on_shot())
## Save the bar layout per class (the player's); an AI companion's isn't.
var persist_layout := true
## Every ability (rank) the caster has learned: the class's (QuestLog.knows()) and its learned spec abilities.
var known: Array[Ability] = []
var slots: Array = []
## Seconds left per bar slot (mirrors the ability's cooldown; read-only, use set_cooldown()).
var cooldowns: Array = []
var gcd_remaining := 0.0
var auto_attack_enabled := false
## {ability, index, target, elapsed}, or empty when nothing is being cast. The cast bar reads it.
var active_cast: Dictionary = {}
## slot index -> seconds its buff / DoT has left (the bar slot glows, as 2D)
var active_slot_buffs: Dictionary = {}
## Active self buffs: {ability, remaining}.
var buffs: Array = []

## Active damage-over-time effects: {target, ability, tick_interval, tick_timer, remaining, ramp_multiplier, stacks}.
var _dots: Array = []
## Active heal-over-time effects: {target, ability, tick_timer, remaining}.
var _hots: Array = []
## ability name -> seconds of cooldown left
var _cd: Dictionary = {}
var _auto_attack_timer := 0.0
## Echo Strike extra hits so far (tests).
var echo_strikes := 0
var _out_of_range_notified := false
## talents: effective() copies by ability name, and the ranks they were made for
var _effective: Dictionary = {}
var _effective_key := ""
## target instance id -> {"stacks", "time"} (marks), {"amount", "time"} (Exposed Weakness, shatter)
var _marks: Dictionary = {}
var _vuln: Dictionary = {}
var _shatter: Dictionary = {}
## Bloodlust stacks: seconds left each
var _kill_haste: Array = []
var _rush_charged := false
var _second_wind_t := 0.0
## Pandemic's window: any infected enemy dying spreads its DoTs to everything near it
var epidemic_left := 0.0
## Inspiration: seconds of its damage reduction left on the caster
var _inspired := 0.0
## Armed / arming traps: {node, ability, arm, remaining, pos}
var _traps: Array = []
var _bleed: Ability
## Seconds Counterstrike (requires_avoid) stays usable after a dodge or block.
var _avoid_left := 0.0
## A channel in progress: seconds to its next tick.
var _channel_tick := 0.0
## Harmful effects on the caster that tick (a mob's venom): {ability, remaining, tick_timer, source}.
var debuffs: Array = []


func _ready() -> void:
	add_to_group(&"ability_systems")
	slots.resize(SLOT_COUNT)
	cooldowns.resize(SLOT_COUNT)
	cooldowns.fill(0.0)
	if caster == null:
		caster = get_parent()
	QuestLog.instance().talents_changed.connect(_on_talents_changed)
	buffs_changed.connect(_sync_buff_stats)


## Loads the caster's class abilities: the bar starts with the level-1 abilities (as 2D), then the saved layout.
func load_class(stats: PlayerStats) -> void:
	known = _known_for(stats)
	var starting := known.filter(func(a: Ability) -> bool: return a.unlock_level <= 1)
	for i in SLOT_COUNT:
		slots[i] = starting[i] if i < starting.size() else null
	_cd.clear()
	active_slot_buffs.clear()
	buffs.clear()
	_dots.clear()
	_hots.clear()
	_clear_traps()
	_marks.clear()
	_vuln.clear()
	_shatter.clear()
	_kill_haste.clear()
	_effective.clear()
	debuffs.clear()
	_avoid_left = 0.0
	active_cast = {}
	gcd_remaining = 0.0
	auto_attack_enabled = false
	var layout: Array = QuestLog.instance().bar_layout_for(stats.class_id) if persist_layout else []
	if not layout.is_empty():
		for i in mini(layout.size(), SLOT_COUNT):
			var key := Ability.parse_rank_key(String(layout[i]))
			var a := find_ability(key[0]) if String(layout[i]) == String(key[0]) else find_rank(key[0], int(key[1]))
			slots[i] = a if a and a.is_unlocked(_level()) else null
	_sync_buff_stats()
	for i in SLOT_COUNT:
		cooldowns[i] = 0.0
	bar_changed.emit()
	cooldowns_changed.emit()


## The class abilities (ranks) it has learned and the spec abilities: an invested spec's baseline and ability talents
## (Talents.granted_abilities()) and trainer abilities of a spec with a point in it.
func _known_for(stats: PlayerStats) -> Array[Ability]:
	var ql := QuestLog.instance()
	var own: bool = caster != null and caster.has_method("knows_ability")
	var out: Array[Ability] = stats.class_abilities().filter(func(a: Ability) -> bool:
		return caster.knows_ability(a) if own else ql.knows(stats.class_id, a))
	var t: Talents = stats.talents() if stats.has_method("talents") else null
	if t == null:
		return out
	var granted := t.granted_abilities()
	for a: Ability in stats.spec_abilities():
		if granted.has(a.ability_name) or (t.invested(a.spec_id) and (caster.knows_ability(a) if own else ql.has_trained(stats.class_id, a.ability_name))):
			out.append(a)
	return out


## Whom the caster fights or heals: its own pick (combat_target(): an AI companion) or the player's selection.
func current_target() -> Node:
	if caster != null and caster.has_method("combat_target"):
		return caster.combat_target()
	return Targeting.instance().current_target


## Talents committed / reset or a spec ability trained: re-read what the caster knows (the bar keeps what it still
## knows, by name).
func refresh_known() -> void:
	if caster == null or caster.get("stats") == null:
		return
	var top_before := {}
	for a in known:
		top_before[a.ability_name] = maxi(int(top_before.get(a.ability_name, 0)), a.rank)
	known = _known_for(caster.stats)
	_effective.clear()
	for i in SLOT_COUNT:
		if slots[i] == null:
			continue
		var s: Ability = slots[i]
		var top := find_ability(s.ability_name)
		var same := find_rank(s.ability_name, s.rank)
		if top and s.rank >= int(top_before.get(s.ability_name, s.rank)):
			slots[i] = top                    # it held the best rank: a newly learned rank takes its place (Classic)
		else:
			slots[i] = same if same else top
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	bar_changed.emit()
	cooldowns_changed.emit()


func _on_talents_changed() -> void:
	refresh_known()


## The highest rank of `ability_name` the caster has learned (null if none).
func find_ability(ability_name: String) -> Ability:
	var best: Ability = null
	for a in known:
		if a.ability_name == ability_name and (best == null or a.rank > best.rank):
			best = a
	return best


## That rank of `ability_name`, if learned.
func find_rank(ability_name: String, rank: int) -> Ability:
	for a in known:
		if a.ability_name == ability_name and a.rank == rank:
			return a
	return null


func is_learned(ability: Ability) -> bool:
	return ability != null and find_rank(ability.ability_name, ability.rank) != null


## Class abilities (and ranks) the trainer starts teaching between the two levels: what a level-up announces.
func newly_trainable(old_level: int, new_level: int) -> Array[Ability]:
	if caster == null or caster.get("stats") == null:
		return []
	return caster.stats.class_abilities().filter(func(a: Ability) -> bool:
		return not a.is_free() and a.unlock_level > old_level and a.unlock_level <= new_level and not is_learned(a))


## Drops `ability` (a rank) into bar slot `index` (from the spellbook). Refused while it's level-locked or not learned.
func set_slot(index: int, ability: Ability) -> bool:
	if ability and not ability.is_unlocked(_level()):
		combat_warning.emit("Requires level %d" % ability.unlock_level)
		return false
	var learned := find_rank(ability.ability_name, ability.rank) if ability else null
	if ability and learned == null:
		combat_warning.emit("You haven't learned %s" % ability.ability_name)
		return false
	slots[index] = learned
	active_slot_buffs.erase(index)
	_bar_edited()
	return true


func swap_slots(a: int, b: int) -> void:
	var ab = slots[a]
	slots[a] = slots[b]
	slots[b] = ab
	_bar_edited()


func clear_slot(index: int) -> void:
	slots[index] = null
	active_slot_buffs.erase(index)
	_bar_edited()


func _process(delta: float) -> void:
	for k in _cd.keys():
		_cd[k] -= delta
		if _cd[k] <= 0.0:
			_cd.erase(k)
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	gcd_remaining = maxf(gcd_remaining - delta, 0.0)
	for k in active_slot_buffs.keys():
		active_slot_buffs[k] -= delta
		if active_slot_buffs[k] <= 0.0:
			active_slot_buffs.erase(k)
	var expired := false
	_avoid_left = maxf(_avoid_left - delta, 0.0)
	for i in range(buffs.size() - 1, -1, -1):
		buffs[i].remaining -= delta
		var ab: Ability = buffs[i].ability
		if ab.type == "debuff_dot" and i < buffs.size():
			buffs[i].tick_timer = float(buffs[i].get("tick_timer", 0.0)) + delta
			if buffs[i].tick_timer >= ab.tick_interval - 0.0001:
				buffs[i].tick_timer -= ab.tick_interval
				if caster.has_method("take_damage"):
					caster.take_damage(ab.amount, ab.ability_name, null, ab.debuff_kind)
		if i < buffs.size() and buffs[i].remaining <= 0.0:
			buffs.remove_at(i)
			expired = true
	if expired:
		buffs_changed.emit()
	_tick_timers(delta)
	_process_auto_attack(delta)
	_process_dots(delta)
	_process_hots(delta)
	_process_traps(delta)
	_process_cast(delta)


## Marks, vulnerabilities, Bloodlust stacks, Inspiration, Pandemic's window, Second Wind.
func _tick_timers(delta: float) -> void:
	for d in [_marks, _vuln, _shatter]:
		for k in d.keys():
			d[k].time -= delta
			if d[k].time <= 0.0:
				d.erase(k)
	for i in range(_kill_haste.size() - 1, -1, -1):
		_kill_haste[i] -= delta
		if _kill_haste[i] <= 0.0:
			_kill_haste.remove_at(i)
	_inspired = maxf(_inspired - delta, 0.0)
	epidemic_left = maxf(epidemic_left - delta, 0.0)
	var sw := tv("second_wind")
	if sw > 0.0 and caster and "health" in caster and "max_health" in caster and caster.health > 0.0 \
			and caster.health < caster.max_health * SECOND_WIND_BELOW:
		_second_wind_t += delta
		if _second_wind_t >= SECOND_WIND_EVERY:
			_second_wind_t = 0.0
			caster.heal(caster.max_health * sw)
	else:
		_second_wind_t = 0.0


# ------------------------------------------------------------------ talents

## The caster's talents (null for a class without trees or a caster without PlayerStats).
func talents() -> Talents:
	if caster == null or caster.get("stats") == null or not caster.stats.has_method("talents"):
		return null
	return caster.stats.talents()


## A talent effect's total ("tv": talent value).
func tv(key: String) -> float:
	var t := talents()
	return t.value(key) if t else 0.0


## `ability` with its talent enhancements: A:<name>:<field> effects (amount scales by the value -- +0.08 = 8% more,
## its explicit min / max too --, <field>_pct scales the field, anything else adds to it; pierce switches on, max_stacks
## adds stacks), then the global ones (cost_pct; dot_duration_pct and dot_tick_rate on DoTs; slow_add,
## control_duration_pct and hard_duration_pct on slows / roots / freezes). Cached until the talents change.
func effective(ability: Ability) -> Ability:
	var t := talents()
	if t == null or ability == null or ability.type == "auto_attack":
		return ability
	var key := str(t.ranks)
	if key != _effective_key:
		_effective.clear()
		_effective_key = key
	var cache := ability.train_key()
	if _effective.has(cache):
		return _effective[cache]
	var e := ability.duplicate() as Ability
	var prefix := "A:%s:" % ability.ability_name
	var m := t.mods()
	for k: String in m:
		if not k.begins_with(prefix):
			continue
		var field := k.substr(prefix.length())
		var v := float(m[k])
		if field == "amount":
			e.amount *= 1.0 + v
			if e.amount_min >= 0.0:
				e.amount_min *= 1.0 + v
			if e.amount_max >= 0.0:
				e.amount_max *= 1.0 + v
		elif field == "pierce":
			e.pierce = v > 0.0
		elif field == "max_stacks":
			e.max_stacks += int(v)
		elif field.ends_with("_pct"):
			var base := field.trim_suffix("_pct")
			e.set(base, float(e.get(base)) * (1.0 + v))
		else:
			e.set(field, float(e.get(field)) + v)
	e.cost = maxf(e.cost * (1.0 + t.value("cost_pct")), 0.0)
	if e.type == "damage_over_time":
		e.duration *= 1.0 + t.value("dot_duration_pct")
		e.tick_interval /= 1.0 + t.value("dot_tick_rate")
	var control := t.value("control_duration_pct")
	if e.slow_amount > 0.0:
		e.slow_amount = minf(e.slow_amount + t.value("slow_add"), 0.95)
		e.slow_duration *= 1.0 + control
	e.root_duration *= 1.0 + control + t.value("hard_duration_pct")
	e.freeze_duration *= 1.0 + control + t.value("hard_duration_pct")
	e.cooldown = maxf(e.cooldown, 0.0)
	e.cast_time = maxf(e.cast_time, 0.0)
	e.speed_multiplier = minf(e.speed_multiplier, 2.0)
	_effective[cache] = e
	return e


# ------------------------------------------------------------------ queries

func is_casting() -> bool:
	return not active_cast.is_empty()


## Crit chance now: Reflex / 500 plus active buffs (Target Acquired) and talents.
func crit_chance() -> float:
	var c: float = caster.stats.crit_chance() + tv("crit")
	for b in buffs:
		c += (b.ability as Ability).crit_bonus
	return c


## Move speed multiplier from active buffs.
func speed_multiplier() -> float:
	var m := 1.0
	for b in buffs:
		m *= (b.ability as Ability).speed_multiplier
	return m


## Incoming damage reduction: the strongest active buff, then the talents' (always-on, below 30% health, while a
## shield of yours holds, Inspiration) multiply on top, and a stance's extra damage taken (negative reduction); capped
## at 90% as 2D.
func damage_reduction() -> float:
	var dr := 0.0
	for b in buffs:
		dr = maxf(dr, (b.ability as Ability).damage_reduction)
	var keep := 1.0 - dr
	keep *= 1.0 - tv("dr")
	if caster and "health" in caster and "max_health" in caster and caster.health < caster.max_health * 0.3:
		keep *= 1.0 - tv("low_hp_dr")
	if caster and caster.get("shield") != null and caster.shield.has_method("is_active") and caster.shield.is_active():
		keep *= 1.0 - tv("shield_dr")
	if _inspired > 0.0:
		keep *= 1.0 - tv("heal_dr")
	keep *= 1.0 + tv("damage_taken_pct")          # (Starblade's Edge Stance: more damage taken; can go below 0)
	return minf(1.0 - keep, 0.9)


## Seconds of cooldown `ability` has left.
func cooldown_left(ability: Ability) -> float:
	return float(_cd.get(ability.ability_name, 0.0)) if ability else 0.0


func set_cooldown(ability: Ability, seconds: float) -> void:
	if seconds > 0.0:
		_cd[ability.ability_name] = seconds
	else:
		_cd.erase(ability.ability_name)
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	cooldowns_changed.emit()


## The HoTs ticking on `target`.
func get_hots_on_target(target: Node) -> Array:
	return _hots.filter(func(h: Dictionary) -> bool: return is_instance_valid(h.target) and h.target == target)


## A slowing debuff on us (a bounty elite's web): a buff that only cuts move speed, shown on the buff bar.
func apply_slow_debuff(amount: float, time: float, debuff_name := "Slowed") -> void:
	if is_cc_immune():
		return
	var a := Ability.new()
	a.ability_name = debuff_name
	a.debuff_kind = "snare"
	a.type = "buff"
	a.speed_multiplier = clampf(1.0 - amount, 0.1, 1.0)
	a.duration = time
	a.icon_color = Color(0.75, 0.75, 0.7)
	a.icon_texture = UIIcons.aura(debuff_name)
	add_buff(a)


## A buff cast on us by someone (an ally's Adrenal Boost): same as our own. Breaks free of slows with cc_immune.
func add_buff(ability: Ability) -> void:
	for i in range(buffs.size() - 1, -1, -1):        # recasting refreshes rather than stacks
		if buffs[i].ability.ability_name == ability.ability_name or (ability.cc_immune and buffs[i].ability.debuff_kind == "snare"):
			buffs.remove_at(i)
	buffs.append({"ability": ability, "remaining": ability.duration, "tick_timer": 0.0})
	buffs_changed.emit()


## A harmful effect that ticks on us (a mob's venom: damage_type `kind`, "poison" / "disease"): shown on the buff bar,
## removed by a cleanse of its kind (Purge).
func apply_debuff_dot(debuff_name: String, kind: String, per_tick: float, interval: float, time: float) -> void:
	var a := Ability.new()
	a.ability_name = debuff_name
	a.type = "debuff_dot"
	a.debuff_kind = kind
	a.amount = per_tick
	a.tick_interval = interval
	a.duration = time
	a.icon_color = Color(0.55, 0.85, 0.25)
	a.icon_texture = UIIcons.aura("Poisoned")
	add_buff(a)


## Removes our debuffs of these kinds ("poison", "disease", "snare"). How many went.
func cleanse(kinds: Array) -> int:
	var n := 0
	for i in range(buffs.size() - 1, -1, -1):
		if kinds.has(buffs[i].ability.debuff_kind):
			buffs.remove_at(i)
			n += 1
	if n > 0:
		buffs_changed.emit()
	return n


func has_debuff(kind: String) -> bool:
	return buffs.any(func(b: Dictionary) -> bool: return b.ability.debuff_kind == kind)


func is_cc_immune() -> bool:
	return buffs.any(func(b: Dictionary) -> bool: return (b.ability as Ability).cc_immune)


func is_stealthed() -> bool:
	return buffs.any(func(b: Dictionary) -> bool: return (b.ability as Ability).stealth)


## Anything we do (an ability, a swing) or a hit we take ends stealth.
func break_stealth() -> void:
	for i in range(buffs.size() - 1, -1, -1):
		if (buffs[i].ability as Ability).stealth:
			buffs.remove_at(i)
			buffs_changed.emit()


## In a fight: some enemy has us on its threat table.
func in_combat() -> bool:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and e.has_method("has_threat_on") and e.has_threat_on(caster) and not (e.has_method("is_dead") and e.is_dead()):
			return true
	return false


## We dodged or blocked a blow: Counterstrike (requires_avoid) opens for AVOID_WINDOW s.
func on_avoid() -> void:
	_avoid_left = AVOID_WINDOW


func avoid_window() -> float:
	return _avoid_left


## Attribute points and max health from our buffs go to the caster's stats (it recomputes when they change).
func _sync_buff_stats() -> void:
	if caster == null or caster.get("stats") == null or not ("buff_bonus" in caster.stats):
		return
	var bonus := {}
	var hp := 0.0
	for b in buffs:
		var ab: Ability = b.ability
		for s: String in ab.stat_bonus:
			bonus[s] = float(bonus.get(s, 0.0)) + float(ab.stat_bonus[s])
		hp += ab.max_health_pct
	if bonus == caster.stats.buff_bonus and is_equal_approx(hp, caster.stats.buff_health_pct):
		return
	caster.stats.buff_bonus = bonus
	caster.stats.buff_health_pct = hp
	if caster.has_method("refresh_stats"):
		caster.refresh_stats()


## The DoTs ticking on `target`.
func get_dots_on_target(target: Node) -> Array:
	return _dots.filter(func(d: Dictionary) -> bool: return is_instance_valid(d.target) and d.target == target)


## Marks of yours on `target` (Marked Prey, Perfect Shot).
func marks_on(target: Node) -> int:
	return int(_marks.get(target.get_instance_id(), {}).get("stacks", 0)) if target else 0


## Traps placed and not yet sprung (tests).
func traps() -> Array:
	return _traps


## The equipped weapon (the caster's own equipped_weapon(), else QuestLog.gear primary_weapon), or null.
func weapon() -> Item:
	if caster != null and caster.has_method("equipped_weapon"):
		return caster.equipped_weapon()
	return QuestLog.instance().gear.get_item("primary_weapon")


## Line of sight from the caster's eyes (los_origin(); WoW checks from the head), not from the weapon: the animated
## muzzle hangs by the leg in the idle gun pose, where a dune between it and the target would block a shot the
## character can plainly see.
func has_line_of_sight(target: Node) -> bool:
	var from: Vector3 = caster.los_origin() if caster.has_method("los_origin") else caster.muzzle_position()
	var to: Vector3 = target.aim_point() if target.has_method("aim_point") else (target as Node3D).global_position
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER, [caster.get_rid()])
	return caster.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ auto-attack (as 2D, WoW toggle)

## The Attack ability: stops auto-attack if it's on, else starts it on the current target (a hostile one that's
## alive; range and line of sight are checked swing by swing, so it can be switched on from afar). True if it's on.
func toggle_auto_attack() -> bool:
	if auto_attack_enabled:
		stop_auto_attack()
		return false
	var target := current_target()
	if target == null or not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		combat_warning.emit("No target")
		return false
	if not Targeting.is_hostile(target):
		combat_warning.emit("Invalid target")
		return false
	if weapon() == null or weapon().weapon_speed <= 0.0:
		combat_warning.emit("No weapon equipped")
		return false
	start_auto_attack()
	return true


## Melee weapon (swings keep their timer through casts) or ranged (paused by a cast bar): the weapon's catalog
## weapon_type, else the class's attack_animation.
func is_melee() -> bool:
	var w := weapon()
	var t := w.weapon_type() if w else ""
	if t != "":
		return t == "melee"
	return String(caster.stats.class_data.get("attack_animation", "shoot")) == "melee"


## Swing timer for the HUD: {"elapsed", "duration", "paused"} (duration 0 without a weapon).
func swing_timer() -> Dictionary:
	var dur := attack_interval()
	return {"elapsed": minf(_auto_attack_timer, dur), "duration": dur, "paused": is_casting() and not is_melee()}


func start_auto_attack() -> void:
	if _in_sanctuary():
		return
	if not auto_attack_enabled:
		auto_attack_enabled = true
		_out_of_range_notified = false
		# first shot comes quickly instead of after a full weapon swing
		var w := weapon()
		_auto_attack_timer = maxf(_auto_attack_timer, (attack_interval() if w else 2.0) - 0.35)


## In a sanctuary (Outpost-42: Outpost42City.in_sanctuary): no hostile ability, no auto-attack.
func _in_sanctuary() -> bool:
	return caster != null and caster.is_inside_tree() and Outpost42City.in_sanctuary(caster.get_tree())


func stop_auto_attack() -> void:
	auto_attack_enabled = false
	_out_of_range_notified = false


## A weapon attack or strike (not a spell) engages its target: auto-attack starts if it's off.
func _engage(ability: Ability) -> void:
	if ability.effect_source != "cast_hand":
		start_auto_attack()


func _process_auto_attack(delta: float) -> void:
	if auto_attack_enabled and is_casting() and not is_melee():
		return                     # a cast bar pauses a ranged weapon's swing timer; it resumes when the cast ends
	_auto_attack_timer += delta
	if not auto_attack_enabled:
		return
	var target := current_target()
	if not Targeting.is_hostile(target) or (target.has_method("is_dead") and target.is_dead()):
		stop_auto_attack()         # (also a friendly target: an NPC selected with a left-click)
		return
	var w := weapon()
	if w == null or w.weapon_speed <= 0.0 or _auto_attack_timer < attack_interval() or is_casting():
		return
	var aa_range: float = float(caster.stats.class_data.get("auto_attack_range", 30.0))
	var distance: float = caster.global_position.distance_to((target as Node3D).global_position)
	if distance > aa_range:
		if not _out_of_range_notified:
			_out_of_range_notified = true
			combat_warning.emit("Out of range")
		return
	if not has_line_of_sight(target):
		if not _out_of_range_notified:
			_out_of_range_notified = true
			combat_warning.emit("Target not in line of sight")
		return
	_auto_attack_timer = 0.0
	_out_of_range_notified = false
	break_stealth()
	var dr := w.damage_range()
	var rolled := randf_range(dr.x, dr.y)
	var amount: float = rolled * (1.0 + caster.stats.stat(String(caster.stats.class_data.get("auto_attack_scaling", "power"))) / 100.0)
	amount *= _damage_mult(null, target)
	var is_crit := randf() < _crit_vs(target)
	if is_crit:
		amount *= crit_multiplier()
	caster.on_shot(target, false, Color(), "")
	_damage(target, roundf(amount), is_crit)
	_after_hit(null, target, is_crit)
	var echo := _relic("echo")
	if not echo.is_empty() and randf() < float(echo.get("chance", 0.2)) and Targeting.is_hostile(target) \
			and not (target.has_method("is_dead") and target.is_dead()):
		echo_strikes += 1                      # Echo Strike: the weapon strikes again at once
		caster.on_shot(target, false, Color(), "")
		_damage(target, roundf(amount), is_crit)


## Seconds between auto-attacks: the weapon's speed, shortened by Haste, the talents' attack speed, Bloodlust stacks
## and attack-speed buffs (Ascendant Blade).
func attack_interval() -> float:
	var w := weapon()
	if w == null or w.weapon_speed <= 0.0:
		return 0.0
	var speed := 1.0 + tv("attack_speed") + tv("kill_haste") * _kill_haste.size()
	for b in buffs:
		speed += (b.ability as Ability).attack_speed_bonus
	return w.weapon_speed / _haste() / speed


## A cast bar's length: the ability's cast time, shortened by Haste.
func cast_duration(ability: Ability) -> float:
	if ability.type == "action":
		return ability.cast_time
	return effective(ability).cast_time / _haste()


## The global cooldown: GCD_DURATION shortened by Haste, never below secondary_stats.gcd_floor.
func gcd_duration() -> float:
	var floor_s := float(PlayerStats.secondary_table().get("gcd_floor", 0.75))
	return maxf(GCD_DURATION / _haste(), floor_s)


func _haste() -> float:
	var h: float = caster.stats.haste_mult() if caster and caster.get("stats") and caster.stats.has_method("haste_mult") else 1.0
	for b in buffs:
		h *= 1.0 + (b.ability as Ability).haste_bonus
	return h


## An equipped Relic effect's data ({} if none).
func _relic(id: String) -> Dictionary:
	return caster.stats.relic_effects.get(id, {}) if caster and caster.get("stats") and "relic_effects" in caster.stats else {}


# ------------------------------------------------------------------ using abilities

## Uses the ability in slot `index` (keys 1-9, a click on the bar). Returns true if it fired or started casting.
func try_use_ability(index: int) -> bool:
	if index < 0 or index >= SLOT_COUNT or slots[index] == null:
		return false
	return _try_use(slots[index], index)


## Uses a learned ability whether or not it's on the bar (an AI companion's kit is bigger than nine slots), on
## current_target() / friendly_target() as a key press would. True if it fired or started casting.
func use(ability: Ability) -> bool:
	if ability == null or not known.has(ability):
		return false
	return _try_use(ability, slots.find(ability))


func _try_use(ability: Ability, index: int) -> bool:
	if (ability.type == "auto_attack" or ability.target_type == "enemy") and _in_sanctuary():
		combat_warning.emit("Outpost-42 is a sanctuary: no fighting here")
		return false
	if ability.type == "auto_attack":           # Attack: a toggle, off the GCD, doesn't cancel a cast (WoW)
		return toggle_auto_attack()
	ability = effective(ability)
	if is_casting():
		interrupt_cast("Cancelled")       # another ability key cancels the cast in progress (2D)
		return false
	if not ability.is_unlocked(_level()):
		combat_warning.emit("Requires level %d" % ability.unlock_level)
		return false
	if not IMPLEMENTED_TYPES.has(ability.type):
		combat_warning.emit("%s: not implemented yet" % ability.ability_name)
		return false
	if cooldown_left(ability) > 0.0:
		combat_warning.emit("%s is not ready yet" % ability.ability_name)
		return false
	if gcd_remaining > 0.0:
		combat_warning.emit("Not ready yet")
		return false
	if ability.cost > 0.0 and not caster.resource.has(ability.cost):
		combat_warning.emit("Not enough %s" % caster.resource.display_name)
		return false
	if ability.out_of_combat and in_combat():
		combat_warning.emit("Can't do that while in combat")
		return false
	if ability.requires_avoid and _avoid_left <= 0.0:
		combat_warning.emit("%s: only after you dodge or block" % ability.ability_name)
		return false
	var target: Node = null
	if ability.type == "revive":
		target = current_target()
		var problem := _revive_problem(ability, target)
		if problem != "":
			combat_warning.emit(problem)
			return false
	elif _needs_enemy(ability):
		target = current_target()
		var problem := _target_problem(ability, target)
		if problem == "" and ability.type == "dot_detonate" and get_dots_on_target(target).is_empty():
			problem = "No DoTs of yours to detonate"
		if problem == "" and ability.min_range > 0.0 and caster.global_position.distance_to((target as Node3D).global_position) < ability.min_range:
			problem = "Too close"
		if problem == "" and not ability.sleep_types.is_empty() and target.has_method("creature_type") \
				and not ability.sleep_types.has(target.creature_type()):
			problem = "Invalid target"
		if problem != "":
			combat_warning.emit(problem)
			return false
	elif ability.target_type == "ally":
		target = friendly_target()
		var problem := _ally_problem(ability, target)
		if problem != "":
			combat_warning.emit(problem)
			return false
	if not ability.stealth:
		break_stealth()
	gcd_remaining = gcd_duration()
	if ability.cast_time > 0.0:
		active_cast = {"ability": ability, "index": index, "target": target, "elapsed": 0.0}
		if ability.channel:                    # a channel costs and starts its cooldown up front; each tick lands
			set_cooldown(ability, ability.cooldown)
			caster.resource.spend(ability.cost)
			_channel_tick = ability.tick_interval / _haste()
			active_cast["at"] = (target as Node3D).global_position if target is Node3D else caster.global_position
		cast_started.emit(ability)
		cooldowns_changed.emit()
		return true
	_dispatch(ability, index, target)
	return true


## A cast that isn't an ability -- gathering ("Gathering...", data/quest_items.json verb): the cast bar fills for
## `seconds` (not hasted), moving or taking damage interrupts it like any cast; cast_finished / cast_interrupted fire
## with the returned Ability (type "action": nothing is dispatched, nothing costs, no GCD).
func start_action(label: String, seconds: float, color := Color(1.0, 0.85, 0.45)) -> Ability:
	if is_casting():
		interrupt_cast("Cancelled")
	var a := Ability.new()
	a.ability_name = label
	a.type = "action"
	a.target_type = "self"
	a.cast_time = seconds
	a.icon_color = color
	a.effect_source = "none"
	active_cast = {"ability": a, "index": -1, "target": null, "elapsed": 0.0, "action": true}
	cast_started.emit(a)
	return a


## Cancels the cast in progress: no effect, no cost, no cooldown. Called when the caster takes damage or moves, or
## another ability key is pressed.
func interrupt_cast(reason := "Interrupted") -> void:
	if not is_casting():
		return
	var ability: Ability = active_cast.ability
	active_cast = {}
	cast_interrupted.emit(ability, reason)


func _process_cast(delta: float) -> void:
	if not is_casting():
		return
	active_cast.elapsed += delta
	var ability: Ability = active_cast.ability
	if ability.channel:
		_channel_tick -= delta
		if _channel_tick <= 0.0001:
			_channel_tick += ability.tick_interval / _haste()
			_channel_effect(ability, active_cast)
		if active_cast.is_empty():
			return
		if active_cast.elapsed >= ability.cast_time / _haste() - 0.0001:
			active_cast = {}
			cast_finished.emit(ability)
		return
	if active_cast.get("action", false):           # (gathering: no ability to dispatch)
		if active_cast.elapsed >= ability.cast_time - 0.0001:
			active_cast = {}
			cast_finished.emit(ability)
		return
	if _needs_enemy(ability) and not Targeting.is_hostile(active_cast.target):
		interrupt_cast("Target lost")
		return
	if active_cast.elapsed < ability.cast_time / _haste():
		return
	var cast := active_cast
	active_cast = {}
	var problem := ""
	if ability.type == "revive":
		problem = _revive_problem(ability, cast.target)
	elif _needs_enemy(ability):
		problem = _target_problem(ability, cast.target)
	elif ability.target_type == "ally":
		if not is_instance_valid(cast.target):
			cast.target = caster
		problem = _ally_problem(ability, cast.target)
	if problem != "":
		combat_warning.emit(problem)
		cast_interrupted.emit(ability, problem)
		return
	_dispatch(ability, cast.index, cast.target)
	var oc := _relic("overclock")
	if not oc.is_empty() and ability.cost > 0.0:
		caster.resource.current = minf(caster.resource.current + ability.cost * float(oc.get("refund", 0.25)), caster.resource.maximum)
		caster.resource.changed.emit(caster.resource.current, caster.resource.maximum)
	cast_finished.emit(ability)


## Does `ability` need a hostile target? (Area damage around the caster doesn't.)
func _needs_enemy(ability: Ability) -> bool:
	return ability.target_type == "enemy" and not ((ability.type == "aoe_damage" and ability.aoe_around_self) or ability.type == "aoe_debuff")


## The "ally" target: the selected friendly target if it has health (an NPC, a party member), else the caster (2D
## _resolve_friendly_target()).
func friendly_target() -> Node3D:
	var t := current_target()
	if t and is_instance_valid(t) and not Targeting.is_hostile(t) and "health" in t and t.has_method("heal"):
		return t as Node3D
	return caster


func _ally_problem(ability: Ability, target: Node3D) -> String:
	if target != caster and ability.cast_range > 0.0 and caster.global_position.distance_to(target.global_position) > ability.cast_range:
		return "Out of range"
	return ""


## Why `target` can't take `ability` now ("" if it can).
func _target_problem(ability: Ability, target: Node) -> String:
	if target == null or not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		return "No target"
	if not Targeting.is_hostile(target):
		return "Invalid target"
	if ability.cast_range > 0.0 and caster.global_position.distance_to((target as Node3D).global_position) > ability.cast_range:
		return "Out of range"
	if not has_line_of_sight(target):
		return "Target not in line of sight"
	return ""


func _dispatch(ability: Ability, index: int, target: Node) -> void:
	if caster.has_method("begin_ability"):
		caster.begin_ability(ability)              # (its clip: data/ability_juice.json)
	set_cooldown(ability, ability.cooldown)
	caster.resource.spend(ability.cost)
	if ability.resource_gain > 0.0:
		caster.resource.set_current(minf(caster.resource.current + ability.resource_gain, caster.resource.maximum))
	match ability.type:
		"damage":
			_use_damage(ability, target)
		"aoe_damage":
			_use_aoe(ability, target)
		"damage_over_time":
			_use_dot(ability, index, target)
		"heal":
			_use_heal(ability, target if target else caster)
		"heal_over_time":
			_use_hot(ability, index, target if target else caster)
		"absorb_shield":
			_use_shield(ability, target if target else caster)
		"buff":
			_use_buff(ability, index, target if target else caster)
		"escape":
			_use_escape(ability)
		"trap":
			_use_trap(ability, target)
		"chain_heal":
			_use_chain_heal(ability)
		"dot_detonate":
			_use_detonate(ability, target)
		"dot_pandemic":
			_use_pandemic(ability)
		"charge":
			_use_charge(ability, target)
		"debuff":
			_use_debuff(ability, target)
		"aoe_debuff":
			_use_aoe_debuff(ability)
		"movement":
			_use_movement(ability)
		"cleanse":
			_use_cleanse(ability, target if target else caster)
		"revive":
			_use_revive(ability, target)
		"create_item":
			_use_create_item(ability)
	CombatJuice.ability(self, ability, target)     # sound + VFX in the class colour
	if caster.has_method("end_ability"):
		caster.end_ability(ability)
	cooldowns_changed.emit()


func _use_damage(ability: Ability, target: Node) -> void:
	if ability.dash_to_target:
		_dash_to(target as Node3D)
	if ability.pull_to_caster:
		_pull(target as Node3D)
	var r := _scale_amount(ability, target)
	var amount: float = r.amount
	if ability.ability_name == "Crush" and _rush_charged:
		amount *= 1.0 + tv("rush_synergy")
		_rush_charged = false
	if ability.ability_name in ["Blade Rush", "Phase Strike"] and tv("rush_synergy") > 0.0:
		_rush_charged = true
	if ability.execute_bonus > 0.0 and target.has_method("get_health_fraction") and target.get_health_fraction() <= 0.3:
		amount *= 1.0 + ability.execute_bonus
	if ability.hard_cc_bonus > 0.0 and target.has_method("is_hard_controlled") and target.is_hard_controlled():
		amount *= 1.0 + ability.hard_cc_bonus      # checked before this hit's own CC lands, as 2D
	caster.on_shot(target, true, ability.icon_color, ability.animation, ability.effect_source)
	_damage(target, roundf(amount), r.is_crit)
	if ability.bonus_threat_multiplier > 0.0 and target.has_method("add_threat"):
		target.add_threat(caster, amount * ability.bonus_threat_multiplier)
	_apply_control(ability, target)
	_after_hit(ability, target, r.is_crit)
	if ability.interrupts and target.has_method("interrupt_cast") and target.interrupt_cast(caster):
		Chat.instance().combat("You interrupt %s." % String(target.get("enemy_name")))
	if ability.ability_name == "Crush" and tv("crush_bleed") > 0.0:
		_apply_bleed(target, amount * tv("crush_bleed"))
	if ability.ability_name == "Plasma Bash" and tv("plasma_cascade") > 0.0:
		_plasma_cascade(ability, target, r.is_crit)
	if ability.pierce:
		for e in _in_line(target as Node3D, ability.cast_range):
			var rr := _scale_amount(ability, e)
			_damage(e, roundf(rr.amount), rr.is_crit)
			_apply_control(ability, e)
			_after_hit(ability, e, rr.is_crit)
	if ability.extra_targets > 0:
		for e in _nearest_others(target as Node3D, CLEAVE_RADIUS, ability.extra_targets):
			var rc := _scale_amount(ability, e)
			_damage(e, roundf(rc.amount), rc.is_crit)
			_apply_control(ability, e)
			_after_hit(ability, e, rc.is_crit)
	if ability.requires_avoid:
		_avoid_left = 0.0                  # (Counterstrike: one per dodge / block)
	_engage(ability)               # a weapon attack on a target engages it, as in WoW


## Slow / root / freeze riders (2D _apply_control_effects(); the talents' control durations are in effective()).
func _apply_control(ability: Ability, target: Node) -> void:
	if ability.slow_amount > 0.0 and ability.slow_duration > 0.0 and target.has_method("apply_slow"):
		target.apply_slow(minf(ability.slow_amount, 0.95), ability.slow_duration)
	if ability.root_duration > 0.0 and target.has_method("apply_root"):
		target.apply_root(ability.root_duration)
	if ability.freeze_duration > 0.0 and target.has_method("apply_freeze"):
		target.apply_freeze(ability.freeze_duration)
		if ability.shatter_bonus > 0.0:
			_shatter[target.get_instance_id()] = {"amount": ability.shatter_bonus, "time": ability.freeze_duration}
	if ability.sleep_duration > 0.0 and target.has_method("apply_sleep") and (ability.sleep_types.is_empty()
			or (target.has_method("creature_type") and ability.sleep_types.has(target.creature_type()))):
		target.apply_sleep(ability.sleep_duration)
	if ability.debuff_duration > 0.0 and target.has_method("apply_debuff") \
			and (ability.weaken > 0.0 or ability.attack_slow > 0.0 or ability.vulnerability > 0.0):
		target.apply_debuff(ability.ability_name, {"weaken": ability.weaken, "attack_slow": ability.attack_slow,
			"vulnerability": ability.vulnerability}, ability.debuff_duration)


## After a hit lands: Exposed Weakness on a crit, Marked Prey marks on a crit, an ability's own marks.
func _after_hit(ability: Ability, target: Node, is_crit: bool) -> void:
	if not is_instance_valid(target):
		return
	if is_crit and tv("crit_vuln") > 0.0:
		_vuln[target.get_instance_id()] = {"amount": tv("crit_vuln"), "time": VULN_TIME}
	var n := (ability.marks if ability else 0) + (1 if is_crit and tv("mark_on_crit") > 0.0 else 0)
	if n > 0:
		var m: Dictionary = _marks.get(target.get_instance_id(), {"stacks": 0, "time": 0.0})
		m.stacks = mini(int(m.stacks) + n, MARK_MAX)
		m.time = MARK_TIME
		_marks[target.get_instance_id()] = m


## Shockwave / Frag Grenade / EMP Burst / Absolute Zero: every enemy within aoe_radius of the caster (aoe_around_self)
## or of the target takes its own damage roll and the ability's control riders (and its interrupt).
func _use_aoe(ability: Ability, target: Node) -> void:
	var centre: Vector3 = caster.global_position if ability.aoe_around_self else (target as Node3D).global_position
	caster.on_shot(target if target else caster, true, ability.icon_color, ability.animation, ability.effect_source)
	var reach := ability.cast_range if ability.cone_angle > 0.0 else ability.aoe_radius
	var facing := _facing(target if target else current_target())
	if ability.cone_angle <= 0.0:
		CombatFX.shockwave(get_tree().current_scene, centre, ability.aoe_radius, ability.icon_color)
	else:
		CombatFX.sparks(get_tree().current_scene, centre + facing * 2.0 + Vector3.UP, 30, ability.icon_color, 5.0, 0.4)
	var hits := 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
			continue
		var to: Vector3 = ((e as Node3D).global_position - centre) * Vector3(1, 0, 1)
		if ability.cone_angle > 0.0 and to.length() > 0.3 and rad_to_deg(absf(facing.signed_angle_to(to, Vector3.UP))) > ability.cone_angle * 0.5:
			continue
		if centre.distance_to((e as Node3D).global_position) <= reach:
			if ability.knockback > 0.0 and e.has_method("knock_back"):
				e.knock_back(to.normalized() if to.length() > 0.05 else facing, ability.knockback, KNOCKBACK_DAZE)
			var r := _scale_amount(ability, e)
			var amount: float = r.amount
			if ability.hard_cc_bonus > 0.0 and e.has_method("is_hard_controlled") and e.is_hard_controlled():
				amount *= 1.0 + ability.hard_cc_bonus
			_damage(e, roundf(amount), r.is_crit)
			_apply_control(ability, e)
			_after_hit(ability, e, r.is_crit)
			if ability.interrupts and e.has_method("interrupt_cast"):
				e.interrupt_cast(caster)
			hits += 1
	if hits == 0:
		combat_warning.emit("%s: no enemies in range" % ability.ability_name)
	else:
		var t: Node = target if target else current_target()
		if t and Targeting.is_hostile(t):
			_engage(ability)           # Shockwave around you engages your selected enemy


## A direct heal on `target` (self, NPC, party member).
func _use_heal(ability: Ability, target: Node3D) -> void:
	var r := _scale_amount(ability)
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	_heal(target, roundf(r.amount), r.is_crit)
	_inspire(target)


## Regen Field / Lifebloom: heals `target` every tick_interval for duration (2D _use_hot()); recasting refreshes it.
func _use_hot(ability: Ability, index: int, target: Node3D) -> void:
	for i in range(_hots.size() - 1, -1, -1):
		if _hots[i].target == target and _hots[i].ability.ability_name == ability.ability_name:
			_hots.remove_at(i)
	_hots.append({"target": target, "ability": ability, "tick_timer": 0.0, "remaining": ability.duration,
		"tick_interval": ability.tick_interval / _haste()})
	active_slot_buffs[index] = ability.duration
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	buffs_changed.emit()


func _process_hots(delta: float) -> void:
	for i in range(_hots.size() - 1, -1, -1):
		var hot: Dictionary = _hots[i]
		var target: Variant = hot.target          # (Variant: the target may have been freed)
		if not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
			_hots.remove_at(i)
			continue
		hot.remaining -= delta
		hot.tick_timer += delta
		if hot.tick_timer >= hot.tick_interval - 0.0001:
			hot.tick_timer -= hot.tick_interval
			var r := _scale_amount(hot.ability)
			_heal(target, roundf(r.amount), r.is_crit)
		if hot.remaining <= 0.0001:
			_hots.remove_at(i)
			buffs_changed.emit()


## Mending Pulse-style shield: `target` absorbs the scaled amount of damage for duration (2D _use_absorb_shield()).
func _use_shield(ability: Ability, target: Node3D) -> void:
	var r := _scale_amount(ability)
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	if target.has_method("apply_absorb_shield"):
		target.apply_absorb_shield(roundf(r.amount), ability.duration)
	if ability.heal_on_cast > 0.0 and target.has_method("heal"):
		_heal(target, roundf(r.amount * ability.heal_on_cast), r.is_crit)


## Buffs land on `target` if it has its own AbilitySystem (a party member), else on the caster (2D: ally buffs fall
## back to yourself without a friendly target). A buff with taunt_radius taunts first (Taunt, Fortress Protocol).
func _use_buff(ability: Ability, index: int, target: Node3D) -> void:
	if ability.taunt_radius > 0.0:
		_taunt(target if ability.target_type == "enemy" else null, ability.taunt_radius)
		if ability.duration <= 0.0:
			return
		target = caster
	if ability.threat_drop > 0.0:
		_drop_threat(ability.threat_drop)
		if ability.duration <= 0.0:
			CombatFX.hologram(get_tree().current_scene, caster.global_position, ability.icon_color, 1.0)
			return
	if ability.target_type == "party":
		for sys: AbilitySystem in party_systems():
			_buff_one(sys, ability)
		CombatFX.shockwave(get_tree().current_scene, caster.global_position, 6.0, ability.icon_color)
		active_slot_buffs[index] = ability.duration
		return
	var on: AbilitySystem = self
	if target != caster and target.get("abilities") is AbilitySystem:
		on = target.abilities
		caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	elif ability.target_type == "ally":
		caster.on_support(caster, ability.icon_color, ability.animation, ability.effect_source)
	_buff_one(on, ability)
	if on == self:
		active_slot_buffs[index] = ability.duration
	var at: Vector3 = (on.caster as Node3D).global_position
	CombatFX.sparks(get_tree().current_scene, at + Vector3.UP * 1.2, 20, ability.icon_color, 2.5, 0.5)


## A buff onto one AbilitySystem; Rally's extra max health comes with the health to fill it.
func _buff_one(on: AbilitySystem, ability: Ability) -> void:
	var c = on.caster
	var before: float = float(c.max_health) if c and "max_health" in c else 0.0
	on.add_buff(ability)
	if ability.max_health_pct > 0.0 and c and "max_health" in c and c.has_method("heal"):
		c.heal(maxf(float(c.max_health) - before, 0.0))


## The party a party buff reaches: us and every party member (group "party", with its own AbilitySystem) within
## PARTY_RANGE.
func party_systems() -> Array:
	var out: Array = [self]
	for m in get_tree().get_nodes_in_group(&"party"):
		if m != caster and is_instance_valid(m) and m.get("abilities") is AbilitySystem \
				and caster.global_position.distance_to((m as Node3D).global_position) <= PARTY_RANGE:
			out.append(m.abilities)
	return out


## Mask Signature: every enemy fighting us loses `fraction` of its threat on us.
func _drop_threat(fraction: float) -> void:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and e.has_method("scale_threat") and e.has_method("has_threat_on") and e.has_threat_on(caster):
			e.scale_threat(caster, 1.0 - fraction)


## Holo-Decoy: every enemy fighting the caster drops it (and leaves it alone for the ability's duration, else
## DECOY_IGNORE seconds, unless the caster hits it); a hologram of the caster lingers where it stood. With Holo-Decoy
## Trap every enemy near it is slowed.
func _use_escape(ability: Ability) -> void:
	var hold := ability.duration if ability.duration > 0.0 else DECOY_IGNORE
	var dropped := 0
	if ability.aggro_drop:
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if e.has_method("drop_aggro_on") and e.has_method("has_threat_on") and e.has_threat_on(caster):
				e.drop_aggro_on(caster)
				dropped += 1
			if e.has_method("ignore_target"):
				e.ignore_target(caster, hold)
	if tv("decoy_slow") > 0.0:
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if is_instance_valid(e) and e.has_method("apply_slow") and caster.global_position.distance_to((e as Node3D).global_position) <= DECOY_SLOW_RADIUS:
				e.apply_slow(minf(tv("decoy_slow"), 0.95), 4.0)
	CombatFX.hologram(get_tree().current_scene, caster.global_position, ability.icon_color, hold)
	if current_target() and Targeting.is_hostile(current_target()):
		stop_auto_attack()
	QuestLog.instance().notify.emit("%s deployed: %d %s lost interest." % [ability.ability_name, dropped, "enemy" if dropped == 1 else "enemies"], "story")


# ------------------------------------------------------------------ movement, threat, targets in a line

## Blade Rush / Phase Strike: the caster lands just in front of the target.
func _dash_to(target: Node3D) -> void:
	if target == null or not (caster is Node3D):
		return
	var from: Vector3 = caster.global_position
	var to := target.global_position
	var dir := Vector3(from.x - to.x, 0.0, from.z - to.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.BACK
	var reach: float = (target.body_radius() if target.has_method("body_radius") else 0.6) + 1.0
	CombatFX.sparks(get_tree().current_scene, from + Vector3.UP, 16, Color(1.0, 0.6, 0.25), 2.0, 0.4)
	caster.global_position = Vector3(to.x, from.y, to.z) + dir * reach
	if "velocity" in caster:
		caster.velocity = Vector3.ZERO


## Magnetic Grasp: the target is hauled to the caster's feet.
func _pull(target: Node3D) -> void:
	if target == null:
		return
	var from: Vector3 = caster.global_position
	var dir := Vector3(target.global_position.x - from.x, 0.0, target.global_position.z - from.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var reach: float = (target.body_radius() if target.has_method("body_radius") else 0.6) + 1.2
	target.global_position = Vector3(from.x, target.global_position.y, from.z) + dir * reach
	if target.has_method("notice"):
		target.notice(caster)


## Taunt: `primary` (if any) and every enemy within `radius` of the caster turn on it -- its threat jumps past the
## top of their threat tables.
func _taunt(primary: Node, radius: float) -> void:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or not e.has_method("add_threat") or (e.has_method("is_dead") and e.is_dead()):
			continue
		if e != primary and caster.global_position.distance_to((e as Node3D).global_position) > radius:
			continue
		var top := 0.0
		var table: Dictionary = e.get("threat_table") if e.get("threat_table") != null else {}
		for k in table:
			top = maxf(top, float(table[k]))
		if e.has_method("notice"):
			e.notice(caster)
		var mine := float(table.get(caster.get_instance_id(), 0.0))
		e.add_threat(caster, maxf(top * 1.5 + 50.0 - mine, 0.0))
		FloatingText3D.spawn_text(e, (e as Node3D).global_position + Vector3.UP * 2.0, "Taunted", Color(1.0, 0.5, 0.3))


## Enemies other than `target` within PIERCE_WIDTH of the line from the caster through it, out to `reach`.
func _in_line(target: Node3D, reach: float) -> Array:
	var out: Array = []
	if target == null:
		return out
	var a: Vector3 = caster.global_position
	var d := target.global_position - a
	d.y = 0.0
	if d.length() < 0.01:
		return out
	d = d.normalized()
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if e == target or not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
			continue
		var p: Vector3 = (e as Node3D).global_position - a
		p.y = 0.0
		var along := p.dot(d)
		if along > 0.0 and along <= reach and (p - d * along).length() <= PIERCE_WIDTH + (e.body_radius() if e.has_method("body_radius") else 0.5):
			out.append(e)
	return out


## Plasma Cascade: Plasma Bash also hits the nearest other enemies (one per rank) within 6 m for PLASMA_CASCADE_SHARE of
## its damage; a crit resets its cooldown.
func _plasma_cascade(ability: Ability, target: Node, is_crit: bool) -> void:
	var others: Array = []
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if e != target and is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) \
				and (target as Node3D).global_position.distance_to((e as Node3D).global_position) <= 6.0:
			others.append(e)
	others.sort_custom(func(x: Node3D, y: Node3D) -> bool:
		return x.global_position.distance_to((target as Node3D).global_position) < y.global_position.distance_to((target as Node3D).global_position))
	for i in mini(int(tv("plasma_cascade")), others.size()):
		var r := _scale_amount(ability, others[i])
		_damage(others[i], roundf(r.amount * PLASMA_CASCADE_SHARE), r.is_crit)
	if is_crit:
		set_cooldown(ability, 0.0)


# ------------------------------------------------------------------ the general kit's own effects

## Breach Charge: dashes to the target (at least min_range away), its control riders (a root), and the fight starts.
func _use_charge(ability: Ability, target: Node) -> void:
	_dash_to(target as Node3D)
	caster.on_shot(target, true, ability.icon_color, "melee", "self")
	_apply_control(ability, target)
	if target.has_method("notice"):
		target.notice(caster)
	if target.has_method("add_threat"):
		target.add_threat(caster, 10.0)
	_engage(ability)


## Flashbang / Neural Jolt / Sedate / Mark Target: control and debuffs without damage; the target turns on you.
func _use_debuff(ability: Ability, target: Node) -> void:
	caster.on_shot(target, true, ability.icon_color, ability.animation, ability.effect_source)
	_apply_control(ability, target)
	if ability.interrupts and target.has_method("interrupt_cast") and target.interrupt_cast(caster):
		Chat.instance().combat("You interrupt %s." % String(target.get("enemy_name")))
	if target.has_method("add_threat") and target.has_method("has_threat_on") and not target.has_threat_on(caster):
		target.add_threat(caster, 1.0)
	if target.has_method("notice") and ability.sleep_duration <= 0.0:
		target.notice(caster)                 # (a sleeper wakes up angry instead: any damage)


## Intimidating Roar: every enemy within aoe_radius of you takes the debuffs (and notices you).
func _use_aoe_debuff(ability: Ability) -> void:
	caster.on_shot(caster, true, ability.icon_color, ability.animation, "self")
	CombatFX.shockwave(get_tree().current_scene, caster.global_position, ability.aoe_radius, ability.icon_color)
	var hits := 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
			continue
		if caster.global_position.distance_to((e as Node3D).global_position) <= ability.aoe_radius:
			_apply_control(ability, e)
			if e.has_method("notice"):
				e.notice(caster)
			hits += 1
	if hits == 0:
		combat_warning.emit("%s: no enemies in range" % ability.ability_name)


## Sidewinder: a leap straight back, away from where you face (onto the ground there).
func _use_movement(ability: Ability) -> void:
	if ability.dash_back <= 0.0 or not (caster is Node3D):
		return
	var back := -_facing(current_target())
	var from: Vector3 = caster.global_position
	var to := from + back * ability.dash_back
	var space: PhysicsDirectSpaceState3D = caster.get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP, to + Vector3.UP, WORLD_LAYER, [caster.get_rid()]))
	if not wall.is_empty():
		to = from + back * maxf(from.distance_to(wall.position) - 0.6, 0.0)
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 3.0, to + Vector3.DOWN * 6.0, WORLD_LAYER, [caster.get_rid()]))
	if not ground.is_empty():
		to.y = ground.position.y + 0.05
	CombatFX.sparks(get_tree().current_scene, from + Vector3.UP, 16, ability.icon_color, 2.0, 0.4)
	caster.global_position = to
	if "velocity" in caster:
		caster.velocity = Vector3.ZERO


## Purge: the ally's (or your own) debuffs of the ability's kinds go.
func _use_cleanse(ability: Ability, target: Node3D) -> void:
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	var sys: AbilitySystem = target.abilities if target.get("abilities") is AbilitySystem else (self if target == caster else null)
	var n := sys.cleanse(ability.cleanse_kinds) if sys else 0
	combat_warning.emit("%s: nothing to remove" % ability.ability_name if n == 0 else "%s removes %d %s" % [ability.ability_name, n, "effect" if n == 1 else "effects"])


## Why `target` can't be revived now ("" if it can): a fallen ally (is_dead() and revive()) in range.
func _revive_problem(ability: Ability, target: Node) -> String:
	if target == null or not is_instance_valid(target) or Targeting.is_hostile(target) or not target.has_method("revive"):
		return "No fallen ally targeted"
	if not (target.has_method("is_dead") and target.is_dead()):
		return "That ally is still standing"
	if ability.cast_range > 0.0 and caster.global_position.distance_to((target as Node3D).global_position) > ability.cast_range:
		return "Out of range"
	return ""


## Resuscitate: the fallen ally gets up with a part of its health (amount = percent of its max).
func _use_revive(ability: Ability, target: Node) -> void:
	caster.on_support(target as Node3D, ability.icon_color, ability.animation, ability.effect_source)
	target.revive(clampf(ability.amount / 100.0, 0.05, 1.0))
	QuestLog.instance().notify.emit("%s is back on their feet." % String(target.get("display_name") if target.get("display_name") else target.name), "system")


## Synthesize Rations: item_count of the consumable into the bags.
func _use_create_item(ability: Ability) -> void:
	var item := Item.create_consumable(ability.item_id, ability.item_count)
	if item == null:
		return
	caster.on_support(caster, ability.icon_color, ability.animation, ability.effect_source)
	if QuestLog.instance().bags.add_item(item):
		QuestLog.instance().notify.emit("You make %d %s." % [ability.item_count, item.item_name], "system")
	else:
		combat_warning.emit("Your bags are full")


## One tick of a channel: Volley's area damage round the spot it was aimed at, Overflow's resource.
func _channel_effect(ability: Ability, cast: Dictionary) -> void:
	match ability.type:
		"restore":
			caster.resource.set_current(minf(caster.resource.current + ability.amount, caster.resource.maximum))
			CombatFX.sparks(get_tree().current_scene, caster.global_position + Vector3.UP * 1.2, 8, ability.icon_color, 1.5, 0.4)
		"aoe_damage":
			var centre: Vector3 = cast.get("at", caster.global_position)
			caster.on_shot(cast.target if is_instance_valid(cast.target) else caster, true, ability.icon_color, ability.animation, ability.effect_source)
			CombatFX.shockwave(get_tree().current_scene, centre, ability.aoe_radius, ability.icon_color)
			for e in get_tree().get_nodes_in_group(&"enemies"):
				if is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) \
						and centre.distance_to((e as Node3D).global_position) <= ability.aoe_radius:
					var r := _scale_amount(ability, e)
					_damage(e, roundf(r.amount), r.is_crit)
					_apply_control(ability, e)
					_after_hit(ability, e, r.is_crit)


## The `count` enemies nearest `target` (not it) within `radius` of it.
func _nearest_others(target: Node3D, radius: float, count: int) -> Array:
	if target == null or not is_instance_valid(target):
		return []
	var from := target.global_position
	var near: Array = get_tree().get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool:
		return e != target and is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) and from.distance_to((e as Node3D).global_position) <= radius)
	near.sort_custom(func(x: Node3D, y: Node3D) -> bool: return from.distance_to(x.global_position) < from.distance_to(y.global_position))
	return near.slice(0, count)


## The flat direction we face: toward `target` when there is one, else the caster's forward.
func _facing(target: Variant) -> Vector3:
	if target is Node3D and is_instance_valid(target) and target != caster:
		var d: Vector3 = ((target as Node3D).global_position - caster.global_position) * Vector3(1, 0, 1)
		if d.length() > 0.05:
			return d.normalized()
	var f: Vector3 = -(caster as Node3D).global_basis.z * Vector3(1, 0, 1)
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


# ------------------------------------------------------------------ traps

## Web Mine: a mine at the target's feet, armed after arm_delay, sprung by the first enemy within aoe_radius (or gone
## after duration).
func _use_trap(ability: Ability, target: Node) -> void:
	var at: Vector3 = (target as Node3D).global_position if target and is_instance_valid(target) else caster.global_position
	var mine := MeshInstance3D.new()
	mine.name = ability.ability_name.replace(" ", "")
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.45
	cyl.height = 0.12
	mine.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.25, 0.3)
	mat.emission_enabled = true
	mat.emission = ability.icon_color
	mat.emission_energy_multiplier = 0.6
	mine.material_override = mat
	get_tree().current_scene.add_child(mine)
	mine.global_position = at + Vector3.UP * 0.06
	caster.on_shot(target if target else caster, true, ability.icon_color, ability.animation, ability.effect_source)
	_traps.append({"node": mine, "ability": ability, "arm": ability.arm_delay, "remaining": ability.duration, "pos": at})


func _process_traps(delta: float) -> void:
	for i in range(_traps.size() - 1, -1, -1):
		var t: Dictionary = _traps[i]
		t.arm -= delta
		t.remaining -= delta
		var ab: Ability = t.ability
		var sprung := false
		if t.arm <= 0.0:
			for e in get_tree().get_nodes_in_group(&"enemies"):
				if is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) \
						and (t.pos as Vector3).distance_to((e as Node3D).global_position) <= ab.aoe_radius:
					sprung = true
					break
		if sprung:
			CombatFX.shockwave(get_tree().current_scene, t.pos, ab.aoe_radius, ab.icon_color)
			for e in get_tree().get_nodes_in_group(&"enemies"):
				if not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
					continue
				if (t.pos as Vector3).distance_to((e as Node3D).global_position) <= ab.aoe_radius:
					if ab.amount > 0.0:
						var r := _scale_amount(ab, e)
						_damage(e, roundf(r.amount), r.is_crit)
					elif e.has_method("notice"):
						e.notice(caster)
					_apply_control(ab, e)
		if sprung or t.remaining <= 0.0:
			if is_instance_valid(t.node):
				(t.node as Node).queue_free()
			_traps.remove_at(i)


func _clear_traps() -> void:
	for t in _traps:
		if is_instance_valid(t.node):
			(t.node as Node).queue_free()
	_traps.clear()


# ------------------------------------------------------------------ the DoT engine

func _use_dot(ability: Ability, index: int, target: Node) -> void:
	var existing: Dictionary = {}
	for d in _dots:
		if d.target == target and d.ability.ability_name == ability.ability_name:
			existing = d
	if not existing.is_empty() and ability.max_stacks > 1:
		existing.stacks = mini(int(existing.stacks) + 1, ability.max_stacks)       # stacking: one more, all refreshed
		existing.remaining = ability.duration
		existing.ability = ability
	else:
		if not existing.is_empty():
			_dots.erase(existing)              # recasting the same DoT on the same target refreshes it
		_add_dot(ability, target)
	active_slot_buffs[index] = ability.duration
	caster.on_shot(target, true, ability.icon_color, ability.animation, ability.effect_source)
	_apply_control(ability, target)          # (Hotshot Frostburn)
	if target.has_method("notice"):
		target.notice(caster)      # the tracer hit lands no damage yet, but the target knows who fired it
	_engage(ability)


func _add_dot(ability: Ability, target: Node, stacks := 1) -> void:
	_dots.append({"target": target, "ability": ability, "tick_interval": ability.tick_interval / _haste(), "tick_timer": 0.0,
		"remaining": ability.duration, "ramp_multiplier": 1.0, "stacks": stacks})


## Crushing Bleed: a stacking bleed of `total` damage over 6 s (3 ticks) on the target.
func _apply_bleed(target: Node, total: float) -> void:
	if not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		return
	var b := Ability.new()
	b.ability_name = "Bleed"
	b.type = "damage_over_time"
	b.damage_scaling = "none"
	b.icon_color = Color(0.8, 0.15, 0.1)
	b.amount = total / 3.0
	b.amount_min = b.amount
	b.amount_max = b.amount
	b.tick_interval = 2.0
	b.duration = 6.0
	b.effect_source = "self"
	b.max_stacks = 3 + int(tv("crush_bleed_stacks"))
	for d in _dots:
		if d.target == target and d.ability.ability_name == "Bleed":
			d.stacks = mini(int(d.stacks) + 1, b.max_stacks)
			d.remaining = b.duration
			return
	_add_dot(b, target)


func _process_dots(delta: float) -> void:
	var i := _dots.size() - 1
	while i >= 0:
		if i >= _dots.size():          # a tick that killed its target can shrink the list (notify_enemy_died)
			i -= 1
			continue
		var dot: Dictionary = _dots[i]
		var target: Variant = dot.target          # (Variant: the target may have been freed)
		if not is_instance_valid(target) or target.is_queued_for_deletion() or (target.has_method("is_dead") and target.is_dead()):
			_dots.remove_at(i)
			i -= 1
			continue
		dot.remaining -= delta
		dot.tick_timer += delta
		if dot.tick_timer >= dot.tick_interval - 0.0001:
			dot.tick_timer -= dot.tick_interval
			var ab: Ability = dot.ability
			var r := _scale_amount(ab, target)
			var amount: float = r.amount * int(dot.get("stacks", 1))
			if ab.dot_subtype == "ramp":
				amount *= dot.ramp_multiplier
				dot.ramp_multiplier = minf(dot.ramp_multiplier + ab.ramp_rate, ab.ramp_cap)
			amount = roundf(amount)
			if ab.dot_subtype == "drain" and ab.drain_fraction > 0.0 and caster.has_method("heal"):
				caster.heal(roundf(amount * ab.drain_fraction))       # before the hit, so a killing tick still heals
			_damage(target, amount, r.is_crit)
		if i < _dots.size() and is_same(_dots[i], dot) and dot.remaining <= 0.0001:
			_dots.remove_at(i)
		i -= 1


## Outbreak: each DoT (and stack) of yours on the target bursts for the ability's amount, Soul Harvest heals you per
## DoT, then the DoTs spread -- fresh -- to the spread_targets nearest other enemies within detonate_radius (0: all).
func _use_detonate(ability: Ability, target: Node) -> void:
	var on := get_dots_on_target(target)
	var n := 0
	for d in on:
		n += int(d.get("stacks", 1))
	caster.on_shot(target, true, ability.icon_color, ability.animation, ability.effect_source)
	var r := _scale_amount(ability, target)
	for d in on:
		_dots.erase(d)
	_damage(target, roundf(r.amount * n), r.is_crit)
	CombatFX.shockwave(get_tree().current_scene, (target as Node3D).global_position, ability.detonate_radius, ability.icon_color)
	if tv("soul_harvest") > 0.0 and caster.has_method("heal"):
		caster.heal(tv("soul_harvest") * on.size())
	var from := (target as Node3D).global_position
	var near: Array = get_tree().get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool:
		return e != target and is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) and from.distance_to((e as Node3D).global_position) <= ability.detonate_radius)
	near.sort_custom(func(x: Node3D, y: Node3D) -> bool: return from.distance_to(x.global_position) < from.distance_to(y.global_position))
	if ability.spread_targets > 0:
		near = near.slice(0, ability.spread_targets)
	for e in near:
		for d in on:
			_spread_dot(d.ability, e)
	_engage(ability)


## Pandemic: every DoT the caster knows goes onto every enemy within aoe_radius, and for `duration` any of them dying
## spreads its DoTs to every enemy within EPIDEMIC_RADIUS.
func _use_pandemic(ability: Ability) -> void:
	var hit := 0
	CombatFX.shockwave(get_tree().current_scene, caster.global_position, ability.aoe_radius, ability.icon_color)
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
			continue
		if caster.global_position.distance_to((e as Node3D).global_position) > ability.aoe_radius:
			continue
		hit += 1
		for a in known:
			if a.type == "damage_over_time":
				_spread_dot(effective(a), e)
		if e.has_method("notice"):
			e.notice(caster)
	epidemic_left = ability.duration
	if hit == 0:
		combat_warning.emit("%s: no enemies in range" % ability.ability_name)


## Puts `ab` on `e` fresh (refreshing one already there).
func _spread_dot(ab: Ability, e: Node) -> void:
	for d in _dots:
		if d.target == e and d.ability.ability_name == ab.ability_name:
			d.remaining = ab.duration
			return
	_add_dot(ab, e)


## An enemy died: its DoTs go, and those that spread jump on -- a spreading DoT (Blight) or any DoT with Contagious to
## the nearest enemy without it within reach, every DoT to every enemy within EPIDEMIC_RADIUS with Epidemic or during
## Pandemic. A kill by this caster also feeds Bloodlust.
func notify_enemy_died(enemy: Node) -> void:
	var dying: Array = []
	for i in range(_dots.size() - 1, -1, -1):
		if _dots[i].target == enemy:
			dying.append(_dots[i])
			_dots.remove_at(i)
	_marks.erase(enemy.get_instance_id())
	_vuln.erase(enemy.get_instance_id())
	_shatter.erase(enemy.get_instance_id())
	if enemy.get("_killer") == caster and tv("kill_haste") > 0.0:
		_kill_haste.append(BLOODLUST_TIME)
		while _kill_haste.size() > BLOODLUST_MAX:
			_kill_haste.pop_front()
	var from := (enemy as Node3D).global_position
	var epidemic := tv("epidemic") > 0.0 or epidemic_left > 0.0
	for dot in dying:
		var ab: Ability = dot.ability
		if ab.ability_name == "Bleed":
			continue
		if epidemic:
			for c in get_tree().get_nodes_in_group(&"enemies"):
				if c != enemy and is_instance_valid(c) and not (c.has_method("is_dead") and c.is_dead()) \
						and from.distance_to((c as Node3D).global_position) <= EPIDEMIC_RADIUS:
					_spread_dot(ab, c)
			continue
		var reach := ab.spread_radius if ab.spreads_on_death and ab.spread_radius > 0.0 else (CONTAGION_RADIUS if tv("contagious") > 0.0 else 0.0)
		if reach <= 0.0:
			continue
		var best: Node3D = null
		for c in get_tree().get_nodes_in_group(&"enemies"):
			if c == enemy or not is_instance_valid(c) or (c.has_method("is_dead") and c.is_dead()):
				continue
			var d := from.distance_to((c as Node3D).global_position)
			if d <= reach and (best == null or d < from.distance_to(best.global_position)) and get_dots_on_target(c).all(
					func(x: Dictionary) -> bool: return x.ability.ability_name != ab.ability_name):
				best = c
		if best:
			_add_dot(ab, best)


# ------------------------------------------------------------------ healing

## Salvation: heals the caster and every ally within aoe_radius, and gives the caster its damage reduction for duration.
func _use_chain_heal(ability: Ability) -> void:
	var targets: Array = [caster]
	for a in get_tree().get_nodes_in_group(&"allies"):
		if is_instance_valid(a) and a != caster and "health" in a and a.has_method("heal") \
				and caster.global_position.distance_to((a as Node3D).global_position) <= ability.aoe_radius:
			targets.append(a)
	CombatFX.shockwave(get_tree().current_scene, caster.global_position, ability.aoe_radius, ability.icon_color)
	for t in targets:
		var r := _scale_amount(ability)
		_heal(t, roundf(r.amount), r.is_crit)
	if ability.damage_reduction > 0.0 and ability.duration > 0.0:
		add_buff(ability)
	_inspire(caster)


## Inspiration: a direct heal on the caster leaves its damage reduction up for 6 s.
func _inspire(target: Node) -> void:
	if target == caster and tv("heal_dr") > 0.0:
		_inspired = 6.0


# ------------------------------------------------------------------ shared

## Rolls `ability`'s amount (explicit range or +/-15%), scales it by the caster's stat (+1% per point), adds the
## caster's Healing Power to heals / HoT ticks / absorb shields (Bulwark Matrix makes those 15% stronger) and Potency to
## tech damage, applies the talents (healing / damage multipliers against `target`), and rolls the crit (x1.8 plus
## talents; Critical Strike counts for heals too): {"amount", "is_crit"} (unrounded).
func _scale_amount(ability: Ability, target: Node = null) -> Dictionary:
	var lo := ability.amount_min if ability.amount_min >= 0.0 else ability.amount * (1.0 - DEFAULT_SPREAD)
	var hi := ability.amount_max if ability.amount_max >= 0.0 else ability.amount * (1.0 + DEFAULT_SPREAD)
	var amount: float = randf_range(lo, hi) * (1.0 + caster.stats.stat(ability.damage_scaling) / 100.0)
	if ability.type in HEAL_TYPES:
		amount += caster.stats.healing_power
		var bulwark := _relic("bulwark")
		if not bulwark.is_empty():
			amount *= 1.0 + float(bulwark.get("bonus", 0.15))
		amount *= 1.0 + tv("heal_pct") + (tv("hot_pct") if ability.type == "heal_over_time" else 0.0) \
			+ (tv("shield_pct") if ability.type == "absorb_shield" else 0.0)
	elif ability.type in DAMAGE_TYPES:
		if ability.is_tech():
			amount += caster.stats.potency
		amount *= _damage_mult(ability, target)
	var is_crit := ability.guaranteed_crit or randf() < _crit_vs(target)
	if is_crit:
		amount *= crit_multiplier()
	return {"amount": amount, "is_crit": is_crit}


func crit_multiplier() -> float:
	return CRIT_MULTIPLIER + tv("crit_mult")


## Crit chance against `target` (Shatter adds against rooted / frozen targets).
func _crit_vs(target: Node) -> float:
	var c := crit_chance()
	if target and is_instance_valid(target) and target.has_method("is_hard_controlled") and target.is_hard_controlled():
		c += tv("crit_vs_hard")
	return c


## The talents' damage multiplier for `ability` (null: an auto-attack) against `target`: all damage, strikes / shots
## (phys) or DoTs (with Plague Mastery and Necrosis), Momentum while moving, Deadeye at range, Entrapment / Tactical
## Advantage against controlled targets; then the target's vulnerabilities (Exposed Weakness, marks, shatter while
## it's frozen).
func _damage_mult(ability: Ability, target: Node) -> float:
	var t := talents()
	if t == null:
		return 1.0
	var m := 1.0 + t.value("damage_pct")
	var valid := target != null and is_instance_valid(target)
	if ability and ability.type == "damage_over_time":
		m += t.value("dot_pct")
		if valid:
			var kinds := {}
			for d in get_dots_on_target(target):
				kinds[d.ability.ability_name] = true
			m += t.value("plague_mastery") * kinds.size()
			if target.has_method("get_health_fraction") and target.get_health_fraction() < 0.3:
				m += t.value("dot_execute")
	elif ability == null or not ability.is_tech():
		m += t.value("phys_pct")
	if "velocity" in caster and Vector2(caster.velocity.x, caster.velocity.z).length() > MOVING_SPEED:
		m += t.value("momentum")
	if valid:
		if caster.global_position.distance_to((target as Node3D).global_position) > FAR_RANGE:
			m += t.value("range_far")
		if target.has_method("control_state"):
			var cs: Dictionary = target.control_state()
			if float(cs.slow) > 0.0:
				m += t.value("vs_slowed")
			if float(cs.root) > 0.0 or float(cs.freeze) > 0.0:
				m += t.value("vs_hard")
		var id := target.get_instance_id()
		var frozen: bool = target.has_method("is_hard_controlled") and target.is_hard_controlled()
		var vuln := float(_vuln.get(id, {}).get("amount", 0.0)) + (float(_shatter.get(id, {}).get("amount", 0.0)) if frozen else 0.0) \
			+ t.value("mark_on_crit") * int(_marks.get(id, {}).get("stacks", 0))
		m *= 1.0 + vuln
	return m


## Heals `target` by up to `amount`; shows the amount actually healed and makes the enemies fighting the target hate
## the caster for half of it (2D _generate_heal_threat()); Symbiotic Link heals the caster for part of a heal on someone
## else. Returns the amount healed.
func _heal(target: Node, amount: float, is_crit: bool) -> float:
	var before: float = target.health
	target.heal(amount)
	var healed: float = float(target.health) - before
	CombatMeter.add_heal(caster, healed)
	if healed > 0.0:
		var at: Vector3 = target.call("aim_point") if target.has_method("aim_point") else (target as Node3D).global_position + Vector3.UP * 1.3
		FloatingText3D.spawn_heal(target, at + Vector3.UP * 0.8, healed, is_crit)
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if e.has_method("has_threat_on") and e.has_threat_on(target):
				e.add_threat(caster, healed * HEAL_THREAT_RATIO)
		if target != caster and tv("self_heal_on_heal") > 0.0 and caster.has_method("heal"):
			caster.heal(healed * tv("self_heal_on_heal"))
	return healed


func _damage(target: Node, amount: float, is_crit: bool) -> void:
	if target.has_method("take_damage"):
		target.take_damage(amount, is_crit, caster)
		caster.resource.on_damage_dealt()
		if tv("threat_pct") > 0.0 and target.has_method("add_threat"):
			target.add_threat(caster, amount * tv("threat_pct"))
		var siphon := _relic("siphon")
		if not siphon.is_empty() and caster.has_method("heal"):
			caster.heal(amount * float(siphon.get("fraction", 0.08)))      # Nanite Siphon


## The caster was hit (TestPlayer3D.take_damage()): Kinetic Absorption builds extra Rage; stealth ends.
func on_hit_taken() -> void:
	break_stealth()
	var extra := tv("rage_on_hit")
	if extra > 0.0 and caster.get("resource") != null:
		caster.resource.set_current(minf(caster.resource.current + extra, caster.resource.maximum))


## How a slot is saved: the name (the best rank learned, then and later), or a rank key for a lower rank kept on purpose.
func _layout_key(a: Variant) -> String:
	if a == null:
		return ""
	var ab := a as Ability
	var top := find_ability(ab.ability_name)
	return ab.ability_name if top == null or ab.rank >= top.rank else "%s (Rank %d)" % [ab.ability_name, ab.rank]


func _level() -> int:
	return int(caster.stats.level) if caster and caster.get("stats") else 1


func _bar_edited() -> void:
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	if persist_layout:
		QuestLog.instance().set_bar_layout(String(caster.stats.class_id), slots.map(func(a: Variant) -> String: return _layout_key(a)))
	bar_changed.emit()
	cooldowns_changed.emit()
