class_name Ability
extends Resource
## One ability (ported from the 2D ability.gd: the same field names, so 2D ability data drops in). Built from
## data/classes.json via Ability.from_dict() (Ability.expand_ranks(): one per Classic rank). Distances are metres (2D
## pixels / 12). AbilitySystem implements the types: damage, aoe_damage, damage_over_time, heal, heal_over_time,
## absorb_shield, buff, escape with their slow / root / freeze riders, trap (Web Mine, Snare Trap), chain_heal
## (Salvation, Mass Mend), dot_detonate (Outbreak), dot_pandemic (Pandemic), and charge (Breach Charge), debuff (control
## and debuffs, no damage: Flashbang, Mark Target), aoe_debuff (Intimidating Roar), movement (Sidewinder), cleanse
## (Purge), revive (Resuscitate), create_item (Synthesize Rations), restore (Overflow: the class resource). Spec
## abilities (data/classes.json spec_abilities) carry spec_id and source: baseline (the first talent point in the tree
## grants it), trainer (bought from the class trainer), talent (an ability node grants it). The class's own abilities
## past level 1, and every rank past the first, are bought from the class trainer too (QuestLog.train()).

@export var ability_name := "Ability"
@export var icon_color := Color.WHITE
@export var icon_texture: Texture2D
## Player level required to use it, or to drag it from the spellbook onto the bar.
@export var unlock_level := 1
## Trainer price in Credits (0 with unlock_level 1: known from the start).
@export var train_cost := 0
## "power" / "precision" / "synapse" / "none": caster stat that scales amount.
@export var damage_scaling := "none"
## damage / aoe_damage / damage_over_time / heal / heal_over_time / absorb_shield / buff / escape / auto_attack (the
## general Attack toggle) / chain_heal / dot_detonate / dot_pandemic / trap / charge / debuff / aoe_debuff / movement /
## cleanse / revive / create_item / restore
@export var type := "damage"
## enemy / ally (a selected friendly target that has health -- NPC, party member -- else yourself) / self / party (you
## and every party member near you: AbilitySystem.PARTY_RANGE)
@export var target_type := "enemy"
## Player animation: shoot / melee / cast; "" = the class's attack_animation (data/classes.json).
@export var animation := ""
## Where the effect comes from: "weapon_muzzle" (the held weapon: shots / tracers from its Socket_Muzzle, melee),
## "cast_hand" (a spell: cast animation + cast bar, then the effect travels from the class's cast_emitter -- the
## Corpsman's left-wrist nanite bracer -- to the target) or "self" (around the caster).
@export var effect_source := "weapon_muzzle"
## Damage dealt, health restored, or (over-time types) per tick.
@export var amount := 10.0
## Explicit roll range for amount; -1 / -1 = amount +/- AbilitySystem.DEFAULT_SPREAD.
@export var amount_min := -1.0
@export var amount_max := -1.0
## metres; 0 = no range check (self abilities)
@export var cast_range := 30.0
@export var cooldown := 1.0
@export var is_toggle := false
## Seconds to channel before the effect lands (cast bar); 0 = instant. Taking damage, moving or pressing another
## ability key interrupts it: no effect, no cost, no cooldown.
@export var cast_time := 0.0
## Class resource (Rage / Energy / Focus) spent when it lands.
@export var cost := 0.0
## aoe_damage
@export var aoe_radius := 0.0
@export var aoe_around_self := false
## buff / over-time duration (s) and tick interval (s)
@export var duration := 0.0
@export var tick_interval := 1.0
## buffs: fraction of incoming damage negated, move speed multiplier, flat crit chance added (0.25 = +25%)
@export var damage_reduction := 0.0
@export var speed_multiplier := 1.0
@export var crit_bonus := 0.0
## Taunt: radius around the caster that also gets taunted.
@export var taunt_radius := 0.0
## Holo-Decoy: every enemy fighting the caster drops it.
@export var aggro_drop := false
## Rimeshot-style slow: fraction of move speed removed for slow_duration seconds.
@export var slow_amount := 0.0
@export var slow_duration := 0.0
## Root: can't move but still attacks. Freeze: can't move or attack.
@export var root_duration := 0.0
@export var freeze_duration := 0.0
## Interrupts the target's cast (an enemy's cast bar: EnemyDrone.interrupt_cast()).
@export var interrupts := false
## trap arm delay (s)
@export var arm_delay := 0.0
## Bonus damage multiplier vs rooted / frozen targets.
@export var hard_cc_bonus := 0.0
## Extra threat as a multiple of the damage dealt.
@export var bonus_threat_multiplier := 0.0
@export var dash_to_target := false
@export var guaranteed_crit := false
## Bonus damage multiplier below 30% target health.
@export var execute_bonus := 0.0
@export var pull_to_caster := false
## DoT subtype: "" / "ramp" (grows each tick by ramp_rate up to ramp_cap) / "drain" (heals the caster drain_fraction).
@export var dot_subtype := ""
@export var ramp_rate := 0.0
@export var ramp_cap := 3.0
@export var drain_fraction := 0.0
## The DoT jumps to the nearest uninfected enemy within spread_radius when its target dies.
@export var spreads_on_death := false
@export var spread_radius := 0.0
@export var detonate_radius := 0.0
## dot_detonate: how many other enemies the DoTs spread to, nearest first (0 = every one within detonate_radius).
@export var spread_targets := 0
## Spec route it belongs to (spellbook tab); "" = the class's general abilities.
@export var spec_id := ""
## How a spec ability is learned: "baseline" / "trainer" / "talent" ("" for the class's own abilities).
@export var source := ""
## Hits every enemy in line with the target, out to cast_range (Piercing Shot, a talented Rail Shot).
@export var pierce := false
## Marks every enemy it hits this many times (Perfect Shot; Marked Prey's damage per mark).
@export var marks := 0
## Enemies it freezes take this much more damage from the caster while frozen (Absolute Zero).
@export var shatter_bonus := 0.0
## A DoT that stacks on one target (recasting adds a stack, up to this many, and refreshes it).
@export var max_stacks := 1
## Class resource gained when it's used (Crushing Blow's Rage).
@export var resource_gain := 0.0
## buffs: auto-attack speed bonus while it lasts (Ascendant Blade)
@export var attack_speed_bonus := 0.0
## Classic ranks (data "ranks": each later rank overrides fields of the first -- unlock_level, train_cost, amount,
## cost...): this one's rank and the ability's highest. Every rank is a separate Ability, bought from the trainer;
## they share a name and a cooldown.
@export var rank := 1
@export var max_rank := 1
## buffs: flat attribute points while it lasts ({"power": 4}: Battle Cry), max health +fraction (Rally), haste
## (casts, GCD, auto-attack: Adrenal Stim), immune to slows / roots (Berserk Protocol), stealth (Camo Field: enemies
## don't notice you; anything you do ends it)
@export var stat_bonus: Dictionary = {}
@export var max_health_pct := 0.0
@export var haste_bonus := 0.0
@export var cc_immune := false
@export var stealth := false
## Only out of combat (Camo Field, Resuscitate, Synthesize Rations).
@export var out_of_combat := false
## The target must be at least this far (m: Breach Charge).
@export var min_range := 0.0
## A strike that also hits this many other enemies near the target (Cleave).
@export var extra_targets := 0
## Only usable for AbilitySystem.AVOID_WINDOW s after you dodge or block a blow (Counterstrike).
@export var requires_avoid := false
## Debuffs on enemies for debuff_duration s: weaken (they deal this much less damage: Intimidating Roar), attack_slow
## (their attacks come this much slower: Shockwave), vulnerability (they take this much more damage from everyone:
## Mark Target).
@export var weaken := 0.0
@export var attack_slow := 0.0
@export var vulnerability := 0.0
@export var debuff_duration := 0.0
## Puts the target to sleep: it can't move or act, and any damage wakes it (Neural Jolt, Sedate). sleep_types limits
## it to creature types (EnemyDrone.creature_type(): beast / humanoid / mech); empty = any.
@export var sleep_duration := 0.0
@export var sleep_types: Array = []
## Every enemy fighting you loses this fraction of its threat on you (Mask Signature).
@export var threat_drop := 0.0
## Leaps this far straight back (Sidewinder).
@export var dash_back := 0.0
## aoe_damage: only enemies in a cone this wide (degrees) in front of you, toward your target (Scatter Shot), knocked
## back this far (m).
@export var cone_angle := 0.0
@export var knockback := 0.0
## Channelled: the cast bar runs for cast_time and the effect lands every tick_interval while it does (Volley, Overflow).
@export var channel := false
## cleanse: debuff kinds removed from the ally (Purge: poison, disease).
@export var cleanse_kinds: Array = []
## create_item: the consumable made (Item.CONSUMABLES id) and how many (Synthesize Rations).
@export var item_id := ""
@export var item_count := 1
## absorb_shield: also heals the target for this fraction of the shield at once (Mending Pulse).
@export var heal_on_cast := 0.0
## A harmful effect on the player (a mob's venom): its kind for cleanses ("poison", "disease"), "" otherwise.
@export var debuff_kind := ""
@export_multiline var description := ""


static func from_dict(d: Dictionary) -> Ability:
	var a := Ability.new()
	for key in d:
		if key == "icon_color" and d[key] is Array:
			var c: Array = d[key]
			a.icon_color = Color(c[0], c[1], c[2], c[3] if c.size() > 3 else 1.0)
		elif key == "icon_texture" and d[key] is String:
			a.icon_texture = load(d[key]) if ResourceLoader.exists(d[key]) else null
		elif key in a:
			a.set(key, d[key])
	if a.icon_texture == null:
		a.icon_texture = UIIcons.ability(a.ability_name)      # (tools/build_icons.gd: one per ability, by name)
	return a


## One Ability per rank of `d`: rank 1 is `d` itself, each entry of d.ranks overrides its fields for the next rank.
static func expand_ranks(d: Dictionary) -> Array[Ability]:
	var out: Array[Ability] = []
	var ranks: Array = d.get("ranks", [])
	var r1 := d.duplicate()
	r1.erase("ranks")
	var base := from_dict(r1)
	base.max_rank = 1 + ranks.size()
	out.append(base)
	for i in ranks.size():
		var a := from_dict(r1.merged(ranks[i], true))
		a.rank = i + 2
		a.max_rank = base.max_rank
		out.append(a)
	return out


## The name a rank is trained and saved under: the ability's name for rank 1, "<name> (Rank N)" after.
static func rank_key(ability_name_: String, rank_: int) -> String:
	return ability_name_ if rank_ <= 1 else "%s (Rank %d)" % [ability_name_, rank_]


## [name, rank] from a rank_key().
static func parse_rank_key(key: String) -> Array:
	var i := key.rfind(" (Rank ")
	if i > 0 and key.ends_with(")"):
		return [key.substr(0, i), int(key.substr(i + 7, key.length() - i - 8))]
	return [key, 1]


func train_key() -> String:
	return rank_key(ability_name, rank)


## "Rank 2" for an ability with ranks, "" for one without.
func rank_text() -> String:
	return "Rank %d" % rank if max_rank > 1 else ""


## Known from the start: a level-1 class ability's first rank costs nothing.
func is_free() -> bool:
	return unlock_level <= 1 and train_cost <= 0 and rank <= 1


## Tech / spell damage, which Potency adds to: DoTs and cast_hand (spell) abilities -- anything that isn't a weapon
## strike or shot.
func is_tech() -> bool:
	return type == "damage_over_time" or effect_source == "cast_hand"


func is_unlocked(level: int) -> bool:
	return level >= unlock_level


## Tooltip lines ([text, colour]) in the 2D tooltip's order: cost / cooldown / range, cast time, what it does (with
## the caster's scaling stat folded in, as 2D _effect_line()), the description, the level requirement.
## `stats` may be null (no scaling shown); `resource_name` names the cost.
func tooltip_lines(stats: PlayerStats, resource_name := "Focus", level := 99) -> Array:
	var lines: Array = []
	var head := PackedStringArray()
	if cost > 0.0:
		head.append("%.0f %s" % [cost, resource_name])
	if cooldown > 0.0:
		head.append("%.0fs cooldown" % cooldown if cooldown >= 1.0 else "%.1fs cooldown" % cooldown)
	if cast_range > 0.0:
		head.append("%.0f m range" % cast_range)
	if not head.is_empty():
		lines.append(["  ·  ".join(head), UIKit.TEXT_DIM])
	if type == "auto_attack":
		var w := QuestLog.instance().gear.get_item("primary_weapon")
		if w and w.weapon_speed > 0.0:
			var sm_aa := 1.0 + (stats.stat(String(stats.class_data.get("auto_attack_scaling", "power"))) / 100.0 if stats else 0.0)
			var r := w.damage_range() * sm_aa
			lines.append(["%s: %.0f-%.0f damage every %.2fs (%.1f DPS)" % [w.item_name, r.x, r.y, w.weapon_speed, w.dps() * sm_aa], UIKit.HEALTH_ENEMY.lightened(0.35)])
		else:
			lines.append(["No weapon equipped", UIKit.TEXT_DIM])
		lines.append(["Toggle  ·  doesn't trigger the global cooldown", UIKit.TEXT_DIM])
		if description != "":
			lines.append([description, UIKit.TEXT])
		return lines
	lines.append(["%.1f sec cast" % cast_time if cast_time > 0.0 else "Instant", UIKit.TEXT_DIM])
	var sm := 1.0 + (stats.stat(damage_scaling) / 100.0 if stats else 0.0)
	var hit := UIKit.HEALTH_ENEMY.lightened(0.35)
	var cc := Color(0.5, 0.78, 0.95)
	match type:
		"damage":
			var lo := (amount_min if amount_min >= 0.0 else amount * 0.85) * sm
			var hi := (amount_max if amount_max >= 0.0 else amount * 1.15) * sm
			lines.append(["Deals %.0f-%.0f damage" % [lo, hi], hit])
		"aoe_damage":
			if channel:
				var vticks := cast_time / maxf(tick_interval, 0.01)
				lines.append(["Deals %.0f damage every %.1fs to every enemy within %.0f m of the target (%.0f per enemy)" % [amount * sm, tick_interval, aoe_radius, amount * sm * vticks], hit])
			elif cone_angle > 0.0:
				lines.append(["Deals %.0f damage to every enemy within %.0f m" % [amount * sm, cast_range], hit])
			else:
				lines.append(["Deals %.0f damage to every enemy within %.0f m" % [amount * sm, aoe_radius], hit])
		"damage_over_time":
			var ticks := duration / maxf(tick_interval, 0.01)
			lines.append(["%.0f damage every %.1fs for %.0fs (%.0f total)" % [amount * sm, tick_interval, duration, amount * sm * ticks], hit])
		"heal":
			lines.append(["Restores %.0f health" % (amount * sm), UIKit.HEALTH.lightened(0.25)])
		"heal_over_time":
			var hticks := duration / maxf(tick_interval, 0.01)
			lines.append(["Restores %.0f health every %.1fs for %.0fs (%.0f total)" % [amount * sm, tick_interval, duration, amount * sm * hticks], UIKit.HEALTH.lightened(0.25)])
		"absorb_shield":
			lines.append(["Absorbs %.0f damage for %.0fs" % [amount * sm, duration], Color(0.45, 0.8, 1.0)])
		"buff", "escape":
			if crit_bonus > 0.0:
				lines.append(["+%.0f%% critical hit chance for %.0fs" % [crit_bonus * 100.0, duration], Color(1.0, 0.85, 0.45)])
			if damage_reduction > 0.0:
				lines.append(["-%.0f%% damage taken for %.0fs" % [damage_reduction * 100.0, duration], cc])
			if speed_multiplier != 1.0:
				lines.append(["%+.0f%% move speed for %.0fs" % [(speed_multiplier - 1.0) * 100.0, duration], Color(1.0, 0.85, 0.45)])
			if aggro_drop:
				lines.append(["Drops all enemy aggro", cc])
			var buff := Color(1.0, 0.85, 0.45)
			var span := ("for %d min" % roundi(duration / 60.0)) if duration >= 120.0 else ("for %.0fs" % duration)
			for s: String in stat_bonus:
				lines.append(["+%.0f %s %s" % [float(stat_bonus[s]), PlayerStats.attribute_name(s), span], buff])
			if max_health_pct > 0.0:
				lines.append(["+%.0f%% maximum health %s" % [max_health_pct * 100.0, span], buff])
			if haste_bonus > 0.0:
				lines.append(["%.0f%% faster casts and global cooldown %s" % [haste_bonus * 100.0, span], buff])
			if attack_speed_bonus > 0.0:
				lines.append(["+%.0f%% attack speed %s" % [attack_speed_bonus * 100.0, span], buff])
			if cc_immune:
				lines.append(["Immune to slows and roots %s; frees you from them" % span, cc])
			if stealth:
				lines.append(["Stealthed %s: enemies don't notice you. Attacking or using an ability ends it" % span, cc])
			if threat_drop > 0.0:
				lines.append(["Every enemy fighting you loses %.0f%% of its threat on you" % (threat_drop * 100.0), cc])
			if target_type == "party":
				lines.append(["On you and your party", UIKit.TEXT_DIM])
		"trap":
			if amount > 0.0:
				lines.append(["A mine at the target: when an enemy comes within %.0f m it deals %.0f damage to everything near it" % [aoe_radius, amount * sm], hit])
			else:
				lines.append(["A trap at the target: it springs when an enemy comes within %.0f m" % aoe_radius, cc])
		"charge":
			lines.append(["Charges you to the target%s" % (" (at least %.0f m away)" % min_range if min_range > 0.0 else ""), cc])
		"debuff":
			if vulnerability > 0.0:
				lines.append(["The target takes %.0f%% more damage from everyone for %.0fs" % [vulnerability * 100.0, debuff_duration], hit])
		"aoe_debuff":
			lines.append(["Hits every enemy within %.0f m of you" % aoe_radius, cc])
		"movement":
			if dash_back > 0.0:
				lines.append(["Leaps %.0f m straight back" % dash_back, cc])
		"cleanse":
			lines.append(["Removes %s effects from the target" % " and ".join(PackedStringArray(cleanse_kinds)), UIKit.HEALTH.lightened(0.25)])
		"revive":
			lines.append(["Brings a fallen ally back to its feet", UIKit.HEALTH.lightened(0.25)])
		"create_item":
			var item_name := String(Item.CONSUMABLES.get(item_id, {}).get("item_name", item_id))
			lines.append(["Makes %d %s" % [item_count, item_name], UIKit.TEXT])
		"restore":
			var rticks := cast_time / maxf(tick_interval, 0.01)
			lines.append(["Restores %.0f %s every %.1fs for %.0fs (%.0f total)" % [amount, resource_name, tick_interval, cast_time, amount * rticks], Color(0.45, 0.65, 1.0)])
		"chain_heal":
			lines.append(["Heals you and every ally within %.0f m for %.0f" % [aoe_radius, amount * sm], UIKit.HEALTH.lightened(0.25)])
			if damage_reduction > 0.0:
				lines.append(["-%.0f%% damage taken for %.0fs" % [damage_reduction * 100.0, duration], cc])
		"dot_detonate":
			var who := "every enemy" if spread_targets <= 0 else ("the nearest enemy" if spread_targets == 1 else "the %d nearest enemies" % spread_targets)
			lines.append(["Detonates your DoTs on the target: %.0f damage per DoT, then spreads them to %s within %.0f m" % [amount * sm, who, detonate_radius], hit])
		"dot_pandemic":
			lines.append(["Applies all your DoTs to every enemy within %.0f m" % aoe_radius, hit])
	if taunt_radius > 0.0:
		lines.append(["Taunts every enemy within %.0f m" % taunt_radius, cc])
	if dash_to_target:
		lines.append(["Dashes you to the target", cc])
	if pull_to_caster:
		lines.append(["Pulls the target to you", cc])
	if pierce:
		lines.append(["Pierces: hits every enemy in line", hit])
	if max_stacks > 1:
		lines.append(["Stacks up to %d times" % max_stacks, hit])
	if slow_amount > 0.0:
		lines.append(["Slows %.0f%% for %.0fs" % [slow_amount * 100.0, slow_duration], cc])
	if root_duration > 0.0:
		lines.append(["Roots for %.1fs" % root_duration, cc])
	if freeze_duration > 0.0:
		lines.append(["Freezes for %.1fs" % freeze_duration, cc])
	if interrupts:
		lines.append(["Interrupts the target's cast", cc])
	if sleep_duration > 0.0:
		var who := "" if sleep_types.is_empty() else " (%s only)" % " / ".join(PackedStringArray(sleep_types))
		lines.append(["Puts it to sleep for %.0fs%s: any damage wakes it" % [sleep_duration, who], cc])
	if weaken > 0.0:
		lines.append(["Weakens: they deal %.0f%% less damage for %.0fs" % [weaken * 100.0, debuff_duration], cc])
	if attack_slow > 0.0:
		lines.append(["Their attacks come %.0f%% slower for %.0fs" % [attack_slow * 100.0, debuff_duration], cc])
	if extra_targets > 0:
		lines.append(["Also strikes %d more enemy next to the target" % extra_targets, hit])
	if cone_angle > 0.0:
		lines.append(["In a %.0f° cone in front of you%s" % [cone_angle, (", knocking them back %.0f m" % knockback) if knockback > 0.0 else ""], cc])
	if heal_on_cast > 0.0:
		lines.append(["Heals the target for %.0f at once" % (amount * sm * heal_on_cast), UIKit.HEALTH.lightened(0.25)])
	if resource_gain > 0.0:
		lines.append(["Generates %.0f %s" % [resource_gain, resource_name], Color(1.0, 0.6, 0.3)])
	if channel:
		lines.append(["Channelled: it lands every %.1fs while you hold still" % tick_interval, UIKit.TEXT_DIM])
	if requires_avoid:
		lines.append(["Usable for %.0fs after you dodge or block" % AbilitySystem.AVOID_WINDOW, UIKit.TEXT_DIM])
	if out_of_combat:
		lines.append(["Only out of combat", UIKit.TEXT_DIM])
	if description != "":
		lines.append([description, UIKit.TEXT])
	if unlock_level > 1:
		lines.append(["Requires level %d" % unlock_level, UIKit.HEALTH_ENEMY if level < unlock_level else UIKit.TEXT_DIM])
	return lines


## A tooltip panel body (its icon and title in the ability colour, then tooltip_lines()), sized for 1080p.
func tooltip(stats: PlayerStats, resource_name := "Focus", level := 99) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.custom_minimum_size.x = 320
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	if icon_texture:
		var ic := TextureRect.new()
		ic.texture = icon_texture
		ic.custom_minimum_size = Vector2(40, 40)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(ic)
	var title := UIKit.label(ability_name, 21, icon_color.lightened(0.15), "head_bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if rank_text() != "":
		head.add_child(UIKit.label(rank_text(), 17, UIKit.TEXT_DIM, "medium", HORIZONTAL_ALIGNMENT_RIGHT))
	vb.add_child(head)
	for l: Array in tooltip_lines(stats, resource_name, level):
		var lab := UIKit.label(String(l[0]), 18, l[1], "medium")
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size.x = 320
		vb.add_child(lab)
	return vb
