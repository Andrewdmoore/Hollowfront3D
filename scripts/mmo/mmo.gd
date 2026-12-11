class_name Mmo
extends Node
## The MMO systems' shared state and runtime (docs/MMO_SYSTEMS.md): rested XP (Rested), death and resurrection
## (GhostRun), reputation (Reputation), achievements and titles (Achievements), the personal vault (Bank) and the mount
## (Mount). Everything a character keeps lives in QuestLog.mmo (saved with the rest of the character's progress, save
## version 9); the vault is per PC (Bank, its own file).
##
## QuestLog.mmo:
##   rested     {"pool": XP banked (doubles kill XP until used), "at": unix time last accounted, "resting": bool}
##   rep        faction id -> standing (Reputation)
##   ach        achievement id -> unix time earned (Achievements)
##   title      the title shown under your name ("" = none)
##   stats      counters the achievements read (kills, deaths, resurrections, ...)
##   mount      {"owned": bool, "rented_until": unix time}
##   death      {"ghost": bool, "corpse": [x, y, z], "sick_until": unix time} (GhostRun)
##
## The node (Mmo.instance(), under /root beside QuestLog) ticks what needs time: rested accrual while you're resting,
## achievement checks after progress changes, the resurrection sickness running out.

## Tests: the clock rested XP and timers read (unix seconds; < 0 = the real clock).
static var clock_override := -1.0
static var _instance: Mmo

var _since_rest_check := 0.0
var _ach_dirty := false
## The achievement sweep under way (-1: none): PER_FRAME achievements a frame.
var _sweep := -1
const PER_FRAME := 14


static func instance() -> Mmo:
	if _instance == null or not is_instance_valid(_instance):
		_instance = Mmo.new()
		_instance.name = "Mmo"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


static func now() -> float:
	return clock_override if clock_override >= 0.0 else Time.get_unix_time_from_system()


## The character's MMO state (a section of QuestLog.mmo, created on first use).
static func section(key: String) -> Dictionary:
	var m: Dictionary = QuestLog.instance().mmo
	if not m.has(key) or not m[key] is Dictionary:
		m[key] = {}
	return m[key]


## A counter the achievements read (kills, deaths, ...).
static func stat(key: String) -> int:
	return int(section("stats").get(key, 0))


static func count(key: String, n := 1) -> void:
	var s := section("stats")
	s[key] = int(s.get(key, 0)) + n
	QuestLog.instance().mark_changed()


## Save version 9 brings these systems: an old save starts with nothing banked, standing from the quests it has
## already turned in (Reputation.retro()), and the achievements it has already earned (silently, no toasts).
static func migrate(ql: QuestLog, from_version: int) -> void:
	if from_version >= 9:
		return
	ql.mmo = {}
	if from_version > 1 or not ql.flags.is_empty():
		ql.flags["pioneer"] = true          # (a character from before these systems: the Pioneer feat)
	if ql != QuestLog.instance():
		return                              # (a spare log -- tests, tools: the rebuild below writes to the live one)
	Reputation.retro(ql)
	Achievements.check_all(false)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var ql := QuestLog.instance()
	ql.changed.connect(func() -> void: _ach_dirty = true)
	ql.discovered.connect(func(_k: String) -> void: _ach_dirty = true)
	ql.zone_completed.connect(func(_z: String) -> void: _ach_dirty = true)


func _process(delta: float) -> void:
	_since_rest_check += delta
	if _since_rest_check >= 1.0:
		_since_rest_check = 0.0
		Rested.update(get_tree())
		GhostRun.tick(get_tree())
		Mount.tick(get_tree())
		MmoWorld.populate(get_tree())
	if _sweep < 0 and _ach_dirty:
		_ach_dirty = false
		_sweep = 0
	if _sweep >= 0:
		Achievements.check_range(_sweep, _sweep + PER_FRAME)
		_sweep += PER_FRAME
		if _sweep >= Achievements.all().size():
			_sweep = -1


## Tests: run any pending achievement sweep to the end now.
func flush_achievements() -> void:
	_ach_dirty = false
	_sweep = -1
	Achievements.check_all(true)
