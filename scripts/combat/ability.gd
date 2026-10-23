class_name Ability
extends Resource
## One ability (ported from the 2D ability.gd: the same field names, so 2D ability data drops in). Built from
## data/classes.json via Ability.from_dict(). Distances are metres (2D pixels / 12). AbilitySystem implements the
## types: damage, aoe_damage, damage_over_time, heal, heal_over_time, absorb_shield, buff, escape with their slow / root
## / freeze riders, and the spec types trap (Web Mine), chain_heal (Salvation), dot_detonate (Outbreak), dot_pandemic
## (Pandemic). Spec abilities (data/classes.json spec_abilities) carry spec_id and source: baseline (the first talent
## point in the tree grants it), trainer (bought from the class trainer), talent (an ability node grants it).

@export var ability_name := "Ability"
@export var icon_color := Color.WHITE
@export var icon_texture: Texture2D
## Player level required to use it, or to drag it from the spellbook onto the bar.
@export var unlock_level := 1
## Trainer price (2D); unused until trainers are ported (abilities unlock by level alone).
@export var train_cost := 0
## "power" / "precision" / "synapse" / "none": caster stat that scales amount.
@export var damage_scaling := "none"
## damage / aoe_damage / damage_over_time / heal / heal_over_time / absorb_shield / buff / escape / auto_attack (the
## general Attack toggle) (implemented);
## chain_heal / dot_detonate / dot_pandemic / trap / toggle (spec routes, later)
@export var type := "damage"
## enemy / ally (a selected friendly target that has health -- NPC, party member -- else yourself) / self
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
		"trap":
			lines.append(["A mine at the target: when an enemy comes within %.0f m it deals %.0f damage to everything near it" % [aoe_radius, amount * sm], hit])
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
	vb.add_child(head)
	for l: Array in tooltip_lines(stats, resource_name, level):
		var lab := UIKit.label(String(l[0]), 18, l[1], "medium")
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size.x = 320
		vb.add_child(lab)
	return vb
