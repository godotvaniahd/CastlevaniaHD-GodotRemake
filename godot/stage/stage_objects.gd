# set.dat placement for one stage (docs/STAGES.md "set.dat"): candles, boss doors, start points, enemy zones.
# Data: res://assets/stage<id>/stage<id>_set.json (tools/rebuild_assets.mjs step 5). Only game-code values; gaps in comments.
#   var so := StageObjects.new(); so.setup(hit, "00_00", [player]); add_child(so)
#   so.start_point(slot) -> Vector2 (set.dat point[slot % count], x already = raw>>1)
class_name StageObjects extends Node2D
const GIM := "res://assets/gimmicks/"
const ENEMY_DIR := "res://assets/enemies/"
const MAX_ENEMIES := 200                 # spawner refuses at 200 (0x8224c478)
const CLASSES := {"mum": preload("res://enemies/mum/enemy_mum.gd"), "DLL_FCzombi": preload("res://enemies/dll_fczombi/enemy_dll_fczombi.gd"), "DLL_FCfishman": preload("res://enemies/dll_fcfishman/enemy_dll_fcfishman.gd"), "DLL_FCredskl": preload("res://enemies/dll_fcredskl/enemy_dll_fcredskl.gd"), "DLL_FCghost": preload("res://enemies/dll_fcghost/enemy_dll_fcghost.gd"), "DLL_FCmeduhead": preload("res://enemies/dll_fcmeduhead/enemy_dll_fcmeduhead.gd"), "zombi": preload("res://enemies/zombie/enemy_zombie.gd"), "sf_bor": preload("res://enemies/ghost/enemy_ghost.gd"), "imp": preload("res://enemies/imp/enemy_imp.gd"), "medusa": preload("res://enemies/medusa_head/enemy_medusa_head.gd")}
const STATIC_CLASSES := {"mum": preload("res://enemies/mum/enemy_mum.gd"), "DLL_Ryukotsu": preload("res://enemies/dll_ryukotsu/enemy_dll_ryukotsu.gd"), "DLL_FuDokugan": preload("res://enemies/dll_fudokugan/enemy_dll_fudokugan.gd"), "DLL_FuKyokotsu": preload("res://enemies/dll_fukyokotsu/enemy_dll_fukyokotsu.gd"), "DLL_FuRyukibi": preload("res://enemies/dll_furyukibi/enemy_dll_furyukibi.gd"), "DLL_PSfishh": preload("res://enemies/dll_psfishh/enemy_dll_psfishh.gd"), "DLL_PSukobach": preload("res://enemies/dll_psukobach/enemy_dll_psukobach.gd"), "DLL_PSgaibon": preload("res://enemies/dll_psgaibon/enemy_dll_psgaibon.gd"), "DLL_FcDraPet": preload("res://enemies/dll_fcdrapet/enemy_dll_fcdrapet.gd"), "DLL_FcGuillotine": preload("res://enemies/dll_fcguillotine/enemy_dll_fcguillotine.gd"), "DLL_FCaltair": preload("res://enemies/dll_fcaltair/enemy_dll_fcaltair.gd"), "DLL_PSberrigan": preload("res://enemies/dll_psberrigan/enemy_dll_psberrigan.gd"), "DLL_PSanfauglir": preload("res://enemies/dll_psanfauglir/enemy_dll_psanfauglir.gd"), "DLL_FuFugubara": preload("res://enemies/dll_fufugubara/enemy_dll_fufugubara.gd"), "DLL_FCbigbat": preload("res://enemies/dll_fcbigbat/enemy_dll_fcbigbat.gd"), "DLL_FuKetsugan": preload("res://enemies/dll_fuketsugan/enemy_dll_fuketsugan.gd"), "DLL_FuSimon": preload("res://enemies/dll_fusimon/enemy_dll_fusimon.gd"), "DLL_FuHisyouka": preload("res://enemies/dll_fuhisyouka/enemy_dll_fuhisyouka.gd"), "DLL_FuHiguruma": preload("res://enemies/dll_fuhiguruma/enemy_dll_fuhiguruma.gd"), "DLL_FuHbsr": preload("res://enemies/dll_fuhbsr/enemy_dll_fuhbsr.gd"), "DLL_PSkillerf": preload("res://enemies/dll_pskillerf/enemy_dll_pskillerf.gd"), "DLL_FCbat": preload("res://enemies/dll_fcbat/enemy_dll_fcbat.gd"), "DLL_FuHannya": preload("res://enemies/dll_fuhannya/enemy_dll_fuhannya.gd"), "DLL_FCcrow": preload("res://enemies/dll_fccrow/enemy_dll_fccrow.gd"), "DLL_FCskl": preload("res://enemies/dll_fcskl/enemy_dll_fcskl.gd"), "DLL_FCbonep": preload("res://enemies/dll_fcbonep/enemy_dll_fcbonep.gd"), "DLL_FCnomi": preload("res://enemies/dll_fcnomi/enemy_dll_fcnomi.gd"), "DLL_FCpanther": preload("res://enemies/dll_fcpanther/enemy_dll_fcpanther.gd"), "DLL_FCaxe": preload("res://enemies/dll_fcaxe/enemy_dll_fcaxe.gd"), "DLL_FClance": preload("res://enemies/dll_fclance/enemy_dll_fclance.gd"), "DLL_FCmummy": preload("res://enemies/dll_fcmummy/enemy_dll_fcmummy.gd"),"DLL_FCwhitedra": preload("res://enemies/dll_fcwhitedra/enemy_dll_fcwhitedra.gd"), "DLL_FCdeath": preload("res://enemies/dll_fcdeath/enemy_dll_fcdeath.gd"), "DLL_FCfranc": preload("res://enemies/dll_fcfranc/enemy_dll_fcfranc.gd"), "DLL_Region": preload("res://enemies/dll_region/enemy_dll_region.gd"), "DLL_PsBeel": preload("res://enemies/dll_psbeel/enemy_dll_psbeel.gd"), "DLL_FcDracula": preload("res://enemies/dll_fcdracula/enemy_dll_fcdracula.gd"), "DLL_FCmedusa": preload("res://enemies/dll_fcmedusa/enemy_dll_fcmedusa.gd"), "armc02": preload("res://enemies/bat/enemy_bat.gd"),"ya_skl": preload("res://enemies/skeleton/enemy_skeleton.gd"), "axe_am": preload("res://enemies/axe_knight/enemy_axe_knight.gd"), "eye": preload("res://enemies/eye/enemy_eye.gd"), "nirus": preload("res://enemies/fleaman/enemy_fleaman.gd"), "fm68": preload("res://enemies/merman/enemy_merman.gd"), "honeb": preload("res://enemies/bone_pillar/enemy_bone_pillar.gd"), "minoHD": preload("res://enemies/minotaur/enemy_minotaur.gd"), "amala": preload("res://enemies/sniper/enemy_sniper.gd"), "boosk": preload("res://enemies/spittle_bone/enemy_spittle_bone.gd"), "matan0": preload("res://enemies/moldy_corpse/enemy_moldy_corpse.gd"), "oferia": preload("res://enemies/frozen_shade/enemy_frozen_shade.gd"), "grasha": preload("res://enemies/glasya_labolas/enemy_glasya_labolas.gd"), "pros": preload("res://enemies/persephone/enemy_persephone.gd"), "wdrag": preload("res://enemies/white_dragon/enemy_white_dragon.gd"), "fu_he": preload("res://enemies/ectoplasm/enemy_ectoplasm.gd"), "syoku": preload("res://enemies/man_eating_plant/enemy_man_eating_plant.gd"), "maze": preload("res://enemies/aliorumnas/enemy_aliorumnas.gd"), "succ": preload("res://enemies/yorick/enemy_yorick.gd"), "sakyu": preload("res://enemies/succubus/enemy_succubus.gd"), "ent": preload("res://enemies/treant/enemy_treant.gd"), "sf_une": preload("res://enemies/une/enemy_une.gd"), "imp": preload("res://enemies/imp/enemy_imp.gd"), "troop": preload("res://enemies/gurkha_master/enemy_gurkha_master.gd"), "snip0": preload("res://enemies/lerajie/enemy_lerajie.gd"), "majo": preload("res://enemies/witch/enemy_witch.gd"), "cyupa": preload("res://enemies/cave_troll/enemy_cave_troll.gd"), "frdm": preload("res://enemies/fire_demon/enemy_fire_demon.gd"), "dula00": preload("res://enemies/dullahan/enemy_dullahan.gd"), "frank": preload("res://enemies/creature/enemy_creature.gd"), "fafni": preload("res://enemies/gergoth/enemy_gergoth.gd"), "harpy": preload("res://enemies/harpy/enemy_harpy.gd"), "fu_sg": preload("res://enemies/skeleton_gunman/enemy_skeleton_gunman.gd"), "halfh": preload("res://enemies/dead_warrior/enemy_dead_warrior.gd"), "buer": preload("res://enemies/buer/enemy_buer.gd"), "disk00": preload("res://enemies/disc_armor/enemy_disc_armor.gd"), "sedm": preload("res://enemies/sea_demon/enemy_sea_demon.gd"), "spec00": preload("res://enemies/specter/enemy_specter.gd"), "evil": preload("res://enemies/malachi/enemy_evil.gd"), "YA_SK7": preload("res://enemies/nova_skeleton/enemy_nova_skeleton.gd"), "mimi00": preload("res://enemies/mimic/enemy_mimic.gd"), "final": preload("res://enemies/final_guard/enemy_final_guard.gd"), "thdm": preload("res://enemies/thunder_demon/enemy_thunder_demon.gd"), "puppet": preload("res://enemies/puppet/enemy_puppet.gd"), "last": preload("res://enemies/menace/enemy_menace.gd"), "asyu": preload("res://enemies/asyu/enemy_asyu.gd"), "brau": preload("res://enemies/brauner/enemy_brauner.gd"), "death": preload("res://enemies/death/enemy_death.gd"), "x1dr00": preload("res://enemies/dracula/enemy_dracula.gd")}   # set.dat enemies list (placed once)   # zone enemy name -> EnemyBase subclass (others: not implemented yet)

static var EMPTY_STAGES := []          # map and collision only (roadmap M4/01): add an id to make a stage map-only; empty since 2026-11-06 (00_03 / 00_04 / 00_09 spawn their built enemies, unbuilt classes are skipped)
var hit: StageHit
var players: Array = []
var player_attacks := HitCheck.PlayerAttacks.new()   # the player attack regions of this step (Pneuma's merge, the enemies' touch switch)
var session: StageSession = null          # players, coop flag, host (stage/stage_session.gd); StageSession.setup adopts it
var data: Dictionary = {}
var candles: Array = []
var boss_doors: Array = []
# Bosses are placed from set.dat (V 2026-11-13); the real boss chest (type 4) stays dormant until the boss is dead (stage end = the first spawned boss-flagged object finished, CONFIRMED 2026-11-15: _stage_boss_done).
# skip_boss = true is the old stand-in (DECISIONS 2026-10-24, tests): no boss in the arena, the chest appears when a player enters its room.
static var skip_boss := false
# Debug tool (V 2026-11-13, roadmap "Hide the debug tools"): a boss chest before each boss arena that ends the stage without the boss kill (debug_end_chest.gd).
static var debug_end_chest := true
var debug_chest: GimmickChest = null
const SPRITE_OF := {"syoku": "fu_he", "puppet": "boss_puppet", "asyu": "boss_asyu", "death": "boss_sgami00", "x1dr00": "boss_x1dr00"}    # classes whose ctor loads another class's sprite set (syoku: CHAPTER2_ENEMIES.md, CONFIRMED ctor)
const BOSS_NAMES := ["fafni", "puppet", "last", "asyu", "brau", "death", "x1dr00"]            # set.dat enemies left out while skip_boss is on
static var REAL_BOSS_STAGES := ["00_00", "00_01", "00_02", "00_03", "00_04", "00_05", "00_07", "00_08", "00_09", "00_10", "00_11"]      # stages with a boss in set.dat: spawn it even with skip_boss on (00_11: DLL_Ryukotsu is its stage boss, CONFIRMED 2026-11-15)
const BOSS_ONLY_STAGES := {"00_04": "asyu"}   # EMPTY_STAGES whose boss is built: only that set.dat enemy spawns (Astarte, docs/enemies/asyu.md)
var boss_skipped := true                 # skip_boss and this stage has no real boss yet (set in setup)
var focus_enemy: EnemyBase = null        # enemy manager +0x28c: the first spawned enemy with the boss byte +0xec (0x8224c478); the stage-intro camera focus
var boss: EnemyBase = null               # the real boss placed from set.dat (the first one = the stage boss); its death wakes the boss chest
signal boss_completed
var boss_flag: bool = false              # stage flag 0x80: the boss has finished (forces every bossDoor open)
var use_host_completion: bool = false     # A puppet can replay death before the host animation ends.
var bosses: Array = []                   # every placed boss (+0xec set); the stage ends with the FIRST spawned one only (focus_enemy, _stage_boss_done)
var iron_maidens: Array = []             # GimmickIronMaiden nodes (stage 00_01), handed to the Puppet Master
var boss_chest: GimmickChest = null      # dormant boss chest until a player reaches its room
var boss_room := -1
var arena_rooms := {}                    # rooms of the boss arena (chest room + every fafniFloor's room)
var arena_floors_broken := false
var fafni_floors: Array = []   # GimmickFafniFloor nodes, handed to Gergoth (enemy_gergoth.gd)
var foot_switches: Array = []
var movers: Array = []                   # StageMover gimmicks (moveFloor, elevator, drawBridge ...), stepped before enemies
var stage_started := false               # gimmick base +0x80 bit 0 cleared for every gimmick (0x8247c3b0, stage flow state 10: the intro camera ended = Hud.timer_started)
var _start_calls: Array[Callable] = []   # gimmick stage_start() callbacks registered through on_stage_start()
var waters: Array = []                   # GimmickSluiceWater volumes (collision mask 8 point test, enemies: is_water)
var nodes_by_index := {}                 # set.dat object index -> node (parent links)
var zones: Array = []
var hard := false
var enemy_count := 0
var cell_objects: Array = []             # cellController placements, made before the zones and enemies
var static_enemies: Array = []           # set.dat enemies list instances
var world_seed := 0                      # G = [0x8291d9f0]+0x84 (0x82479998): seeds each per-object random stream at G + id + 1 (ENEMY_AI.md "Per-object random stream")
var bones: Array = []
var skipped := {}                        # enemy name -> zone count not instantiated (no class yet)

# Hard mode loads the `_set_hard.dat` file (set.dat getter 0x82594ca8 picks slot 1 + (save byte 0xfc4 != 0)): its own enemy / object lists and floats.
static func load_data(stage_id: String, p_hard := false, survival := false) -> Dictionary:
	var dir := "stage00" if stage_id == "00_00" else "stage" + stage_id
	var p := "res://assets/%s/stage%s_set%s.json" % [dir, stage_id, "_hard" if p_hard else ""]
	if survival:   # Survival loads stage/survival_set(_hard).dat instead of the stage's own set (0x82592b18, SURVIVAL.md "Arena"); the map is stage 00_00
		p = "res://assets/stage00/survival_set%s.json" % ("_hard" if p_hard else "")
	elif p_hard and not FileAccess.file_exists(p):
		p = p.replace("_set_hard.json", "_set.json")   # no Hard file for this stage (e.g. a DLC stage): the normal set
	if not FileAccess.file_exists(p):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(p))

func boss_stat_floats() -> Array:
	return _stat_floats("boss")

# set.dat floats [0..2] (normal enemies) / [3..5] (boss flag) of the loaded file (0x825928d0 / 0x82240538); `data` is already the Hard file in Hard.
func _stat_floats(kind: String) -> Array:
	var f = data.get("statScale", {}).get(kind, null)
	return [float(f[0]), float(f[1]), float(f[2])] if f is Array and f.size() >= 3 else [1.0, 1.0, 1.0]

func normal_stat_floats() -> Array:
	return _stat_floats("normal")

func setup(p_hit: StageHit, stage_id: String, p_players: Array, p_hard := false) -> void:
	hit = p_hit
	players = p_players
	if session == null:
		session = StageSession.new()
		session.init_players(p_players)
	hard = p_hard
	world_seed = randi()   # offline the exe takes the ms tick (any start is equivalent); online main.gd seeds the global RNG with the host's start_seed first, so every console draws the same G (session data +0x604)
	boss_skipped = skip_boss and not stage_id in REAL_BOSS_STAGES
	data = load_data(stage_id, hard, StageSession.survival())
	if stage_id in EMPTY_STAGES:   # map-only stage: no objects, zones or enemies, just the debug boss chest by the spawn (and a real boss that is built: BOSS_ONLY_STAGES)
		if DebugTools.enabled():   # debug build only (debug/debug_tools.gd)
			_add_debug_boss_chest()
		if BOSS_ONLY_STAGES.has(stage_id):
			for en in data.get("enemies", []):
				if en.name == BOSS_ONLY_STAGES[stage_id]:
					_add_static_enemy(en)
			if boss != null and boss_chest != null and hit != null:   # the debug chest waits for the boss (it lands where it stands when the boss is removed)
				boss_room = _room_at(boss.position + Vector2(0, -8))
				boss_chest.set_dormant(true)
				hit.invalidate_movers()
		return
	for o in data.get("objects", []):
		if not session.mode_allows(int(o.mode)):
			continue   # mode 1 = co-op 2+ players only, mode 2 = solo only (0x8243f6d0), read from the session
		match o.name:
			"candle": _add_candle(o)
			"survivalItem": _index(o, GimmickSurvivalItem.add_to(self, o))   # gimmick_survival_item.gd; Survival food spawner (Survival sets only)
			"candleRebirth": _add_candle_rebirth(o)   # never placed; built for completeness (candleRebirth.md)
			"candleDlc": _add_candle_dlc(o)   # base candle with its own set.dat record (candleDlc.md)
			"bossDoor": _add_boss_door(o)
			"footSwitch": _add_foot_switch(o)
			"treasureBox": _add_chest(o)   # gimmick_chest.gd
			"setItem": pickups.append_array(GimmickSetItem.add_to(self, o))   # gimmick_set_item.gd
			"moveFloor", "moveFloor2": GimmickMoveFloor.add_to(self, o)   # gimmick_move_floor.gd
			"switch": _index(o, LeverSwitch.add_to(self, o))   # gimmick_lever.gd
			"elevator": _index(o, GimmickElevator.add_to(self, o))   # gimmick_elevator.gd
			"drawBridge": _index(o, GimmickDrawBridge.add_to(self, o))   # gimmick_draw_bridge.gd
			"shutterV": _index(o, GimmickShutter.add_to(self, o))   # gimmick_shutter.gd
			"furiko": _index(o, GimmickPendulum.add_to(self, o))   # gimmick_pendulum.gd
			"rotateNeedle": _index(o, GimmickRotateNeedle.add_to(self, o))   # gimmick_rotate_needle.gd
			"attackBreakWall": _index(o, GimmickBreakWall.add_to(self, o))   # gimmick_break_wall.gd
			"footBreakFloor": _index(o, GimmickFootBreakFloor.add_to(self, o))   # gimmick_foot_break_floor.gd
			"eraseWall": _index(o, GimmickEraseWall.add_to(self, o))   # gimmick_erase_wall.gd
			"attackSwitch": _index(o, GimmickAttackSwitch.add_to(self, o))   # gimmick_attack_switch.gd
			"fafniFloor": fafni_floors.append(_index(o, GimmickFafniFloor.add_to(self, o)))   # gimmick_fafni_floor.gd; Gergoth's floors
			"gear0": _index(o, GimmickGear.add_to(self, o))   # gimmick_gear.gd
			"gearobj": _index(o, GimmickGearDeco.add_to(self, o))   # gimmick_gear_deco.gd
			"bell": _index(o, GimmickBell.add_to(self, o))   # gimmick_bell.gd
			"magnetHook": _index(o, GimmickMagnetHook.add_to(self, o))   # gimmick_magnet_hook.gd
			"cloud": _index(o, GimmickCloud.add_to(self, o))   # gimmick_cloud.gd
			"warpMirror": _index(o, GimmickWarpMirror.add_to(self, o))   # gimmick_warp_mirror.gd
			"sluice": _index(o, GimmickSluice.add_to(self, o))   # gimmick_sluice.gd
			"sluiceWater": _index(o, GimmickSluiceWater.add_to(self, o))
			"balance": _index(o, GimmickBalance.add_to(self, o))   # stage_balance.gd
			"firePillar": _index(o, GimmickFirePillar.add_to(self, o))   # gimmick_fire_pillar.gd
			"menuSwitch": _index(o, GimmickFountain.add_to(self, o))   # gimmick_fountain.gd; the book fountain (RT opens the menu)
			"SearchLight": _index(o, GimmickSearchLight.add_to(self, o))   # gimmick_search_light.gd
			"searchSwitch": _index(o, GimmickSearchSwitch.add_to(self, o))   # gimmick_search_switch.gd; hidden item spots
			"guillotine": _index(o, GimmickGuillotine.add_to(self, o))   # gimmick_guillotine.gd; swing + damage (shapes / draw stand-in)
			"hammer":_index(o, GimmickHammer.add_to(self, o))   # gimmick_hammer.gd; Menace arena pendulum (draw / region corners stand-in)
			"turnFloor": _index(o, GimmickTurnFloor.add_to(self, o))   # gimmick_turn_floor.gd; one-way plank that flips
			"Rock":_index(o, GimmickRock.add_to(self, o))   # gimmick_rock.gd; boulder spawner (rock_boulder.gd)
			"light": _index(o, GimmickLight.add_to(self, o))   # gimmick_light.gd; the swinging lamp of the paintings
			"warpFrame": _index(o, GimmickWarpFrame.add_to(self, o))   # gimmick_warp_frame.gd; the painting warp (draw open)
			"viscera": _index(o, GimmickViscera.add_to(self, o))   # gimmick_viscera.gd (disc redrawn every frame)
			"snow": _index(o, GimmickSnow.add_to(self, o))   # gimmick_snow.gd; weather flakes (flake step INFERRED)
			"diffusionFloor": _index(o, GimmickDiffusionFloor.add_to(self, o))   # gimmick_diffusion_floor.gd; debris kicked up in floor zones (cosmetic)
			"ceilingGuillotine": _index(o, GimmickCeilingGuillotine.add_to(self, o))   # gimmick_ceiling_guillotine.gd; base gimmick_ceiling.gd
			"ceilingEgypt": _index(o, GimmickCeilingEgypt.add_to(self, o))   # gimmick_ceiling_egypt.gd; footSwitch child
			"ceilingPocky": _index(o, GimmickCeilingPocky.add_to(self, o))   # gimmick_ceiling_pocky.gd
			"chandelier": _index(o, GimmickChandelier.add_to(self, o))   # gimmick_chandelier.gd; tilting one-way slab
			"enemySwitch": _index(o, GimmickEnemySwitch.add_to(self, o))   # gimmick_enemy_switch.gd; invisible: opens its bossDoors when its enemy is gone
			"PushBox": _index(o, GimmickPushBox.add_to(self, o))   # gimmick_push_box.gd; pushable solid crate
			"shutterH": _index(o, GimmickShutterH.add_to(self, o))   # gimmick_shutter_h.gd; horizontal sliding gate (lever child)
			"clockHand": _index(o, GimmickClockHand.add_to(self, o))   # gimmick_clock_hand.gd; real-time hands, one-way platforms when horizontal
			"piano": _index(o, GimmickPiano.add_to(self, o))   # gimmick_piano.gd; the walkable keyboard + melody puzzle (00_01)
			"lightningWeather": _index(o, GimmickLightningWeather.add_to(self, o))   # gimmick_lightning_weather.gd; 00_08 storm sky, child of a searchSwitch
			"opdObject": _index(o, GimmickOpdObject.add_to(self, o))   # gimmick_opd_object.gd; animated OPD prop (DLC stages 00_03 / 00_09 / 00_10)
			"cellController": cell_objects.append(o)   # gimmick_cell_controller.gd: the cell grids are made below, after the z_index pass and before the zones and enemies
			"ironMaiden": iron_maidens.append(_index(o, GimmickIronMaiden.add_to(self, o)))   # gimmick_iron_maiden.gd; the Puppet Master's anchors
	for c in get_children():   # gimmicks without their own draw value: behind the characters (draw_order.gd)
		if c is CanvasItem and c.z_index == 0 and not c is Pickup:
			c.z_index = DrawOrder.GIMMICK
	_link_children()
	for o in cell_objects:   # the set.dat loader 0x82594d80 makes every object before the zones and enemies, and a cell writes its tile-3 block at once (0x82383c18): the first-frame drop of an enemy sees it
		_index(o, GimmickCellController.add_to(self, o))
	for z in data.get("zones", []):
		_add_zone(z)
	for en in data.get("enemies", []):
		_add_static_enemy(en)
	if boss == null:   # no boss class placed (an unbuilt boss class): the chest wakes on room entry (no stage uses it now: 00_11 has Ryukotsu)
		boss_skipped = true
	if debug_end_chest and DebugTools.enabled() and not StageSession.survival() and hit != null and (boss != null or boss_chest != null):   # arena = the boss's room, else the real chest's room
		_add_debug_end_chest()

func start_point(slot: int) -> Vector2:
	var s: Array = data.get("spawns", [])
	if s.is_empty():
		return Vector2.INF
	var p = s[slot % s.size()]
	return Vector2(int(p.x), int(p.y))

# Start facing of a slot (player creator 0x8245c990: DLL vt+0x3c(~flag & 1), flag = the low bit of the raw x = the set.dat "flip"; DLL facing 0 = right, INFERRED, FACTS): flag 1 -> right (1), flag 0 -> left (-1).
func start_facing(slot: int) -> int:
	var s: Array = data.get("spawns", [])
	if s.is_empty():
		return 1
	return 1 if int(s[slot % s.size()].get("flip", 1)) != 0 else -1

# snapFloor 0x82377178(x, y, maxdist) (read 2026-11-16, candle.md "Open reads"): steps y' = y, y + 16, ... while y' < limit (limit = y + maxdist, or the stage height when maxdist is 0; 0x40 = 4 probes),
# each with the floor probe 0x823c2d80 (StageHit.floor_ofs: needs tile bit 0x01, slopes give the surface, climbs up to 2 rows); the first non-zero result p returns y' + p + 1; none -> y.
func snap_floor(x: int, y: int, maxdist := 0x40) -> int:
	if hit == null:
		return y
	var limit := y + maxdist if maxdist != 0 else hit.h * 16
	var yy := y
	while yy < limit:
		var p := hit.floor_ofs(x, yy)
		if p != 0:
			return yy + p + 1
		yy += 16
	return y

# snapFloor with range 0 (treasureBox type 4 target): the same walk down to the stage bottom.
func snap_floor_bottom(x: int, y: int) -> int:
	return snap_floor(x, y, 0)

# snapCeil 0x82377208(x, y, maxdist; 0 = limit 0): steps y' = y, y - 16, ... down to max(0, y - maxdist) (4 probes for 0x40) with the ceiling probe 0x823c29c8 (StageHit.ceil_ofs); the first non-zero p returns y' + p.
func snap_ceil(x: int, y: int, maxdist := 0x40) -> int:
	if hit == null:
		return y
	var limit := maxi(0, y - maxdist) if maxdist != 0 else 0   # limit 0 = no clamp, probes up to the map top
	var yy := y
	while yy > limit:
		var p := hit.ceil_ofs(x, yy)
		if p != 0:
			return yy + p
		yy -= 16
	return y

# ---- candle: table 0x821d73f0 (51 x 8 B, read from the patched exe). Group (byte0) = p0 snap, entry = index inside the group (p1).
# byte1 = dest OPD ("dest%02d/p_dest%02d.opd" at 0x821e5b78, 0xff = none -> default sprite), byte2 = start anim (INFERRED: always < anim count).
# Other bytes go to obj+0x110.. (INFERRED drop/anim; drops are another session's job).
const CANDLE_TABLE := [
	[0x00,0xff,0x22,0xff,0x00,0x01,0x1e,0x00],[0x00,0x09,0x00,0x06,0x00,0x01,0x14,0x02],[0x00,0x09,0x01,0x08,0x00,0x00,0x00,0x02],
	[0x00,0x09,0x03,0x0f,0x00,0x01,0x14,0x02],[0x00,0x09,0x04,0x12,0x00,0x03,0x14,0x02],[0x00,0x1a,0x02,0x0c,0x01,0x01,0x14,0x03],
	[0x00,0x1a,0x03,0x0c,0x00,0x00,0x00,0x03],[0x00,0x02,0x01,0x04,0x00,0x01,0x14,0x02],[0x00,0x18,0x00,0x03,0x00,0x01,0x14,0x00],
	[0x00,0x19,0x00,0x02,0x00,0x01,0x14,0x02],[0x00,0x19,0x02,0x07,0x00,0x01,0x14,0x02],[0x00,0x18,0x00,0x03,0x02,0x01,0x14,0x00],
	[0x00,0x01,0x00,0x02,0x00,0x01,0x14,0x02],[0x00,0x24,0x00,0xff,0x00,0x01,0x14,0x00],
	[0x01,0x09,0x02,0x0b,0x00,0x01,0x32,0x02],[0x01,0x14,0x00,0x04,0x00,0x01,0x32,0x00],[0x01,0x19,0x01,0x04,0x00,0x00,0x00,0x00],
	[0x01,0x02,0x00,0x01,0x00,0x01,0x32,0x00],[0x01,0x18,0x02,0x0a,0x00,0x01,0x32,0x02],
	[0x02,0x0c,0x00,0x05,0x00,0x00,0x00,0x00],[0x02,0x0c,0x01,0x05,0x01,0x01,0x1e,0x00],[0x02,0x0c,0x02,0x0b,0x00,0x00,0x00,0x00],
	[0x02,0x0c,0x03,0x0b,0x01,0x01,0x1e,0x00],[0x02,0x0c,0x04,0x0d,0x00,0x00,0x00,0x00],[0x02,0x0c,0x04,0x0d,0x02,0x00,0x00,0x00],
	[0x02,0x0d,0x00,0x00,0x01,0x01,0x1e,0x03],[0x02,0x0e,0x00,0x07,0x00,0x00,0x00,0x02],[0x02,0x0e,0x01,0x07,0x00,0x00,0x00,0x02],
	[0x02,0x0f,0x00,0x04,0x00,0x01,0x1e,0x00],[0x02,0x0f,0x01,0x11,0x01,0x01,0x1e,0x01],[0x02,0x0f,0x02,0x15,0x00,0x01,0x1e,0x00],
	[0x02,0x10,0x00,0x07,0x01,0x01,0x1e,0x03],[0x02,0x10,0x00,0x07,0x03,0x01,0x1e,0x03],[0x02,0x10,0x01,0x0d,0x00,0x01,0x32,0x00],
	[0x02,0x10,0x02,0x14,0x00,0x01,0x1e,0x00],[0x02,0x11,0x00,0x00,0x01,0x01,0x1e,0x00],[0x02,0x11,0x01,0x01,0x01,0x01,0x1e,0x00],
	[0x02,0x15,0x00,0x08,0x01,0x01,0x1e,0x00],[0x02,0x16,0x00,0x06,0x00,0x01,0x14,0x00],[0x02,0x17,0x00,0x08,0x00,0x01,0x32,0x00],
	[0x02,0x18,0x01,0x07,0x00,0x01,0x32,0x03],[0x02,0x18,0x01,0x07,0x02,0x01,0x32,0x03],[0x02,0x1a,0x00,0x05,0x01,0x01,0x1e,0x00],
	[0x02,0x1c,0x00,0x06,0x01,0x01,0x1e,0x01],[0x02,0x1c,0x01,0x06,0x00,0x00,0x00,0x01],
	[0x02,0x09,0xff,0x01,0x00,0x00,0x00,0x02],[0x02,0x09,0xfd,0x03,0x00,0x00,0x00,0x02],[0x02,0x02,0x03,0x08,0x00,0x00,0x00,0x02],
	[0x02,0x02,0x02,0x06,0x00,0x01,0x1e,0x00],[0x02,0x02,0x04,0x0a,0x00,0x01,0x1e,0x00],[0x02,0x24,0x01,0xff,0x00,0x01,0x1e,0x00]]

func _candle_entry(group: int, variant: int) -> Array:
	var n := 0
	var first: Array = []
	for e in CANDLE_TABLE:
		if e[0] == group:
			if n == variant:
				return e
			if n == 0:
				first = e
			n += 1
	return first if not first.is_empty() else CANDLE_TABLE[0]   # Init 0x82381100: p1 >= the group's count -> the group's first record

func _add_candle(o: Dictionary) -> void:
	var f: Dictionary = o.fields
	var group: int = {"none": 0, "ceiling": 1, "floor": 2}[f.snap]
	var x := int(o.x)
	var y := int(o.y)
	if group == 2:
		y = snap_floor(x, y)
	elif group == 1:
		y = snap_ceil(x, y)
	var c := Candle.new()
	c.z_index = DrawOrder.BG_OBJECT   # candle: BG layer, in front of the tiles, behind Soma (draw_order.gd)
	c.position = Vector2(x, y)
	c.entry = _candle_entry(group, int(f.variant))
	add_child(c)
	c.build()
	var flags := int(o.params[2]) if o.params.size() > 2 else 0   # obj+0xec
	c.broke.connect(func(cd): _drop(cd, flags))
	candles.append(c)

# candleDlc (create 0x82383260, Init 0x82383328; docs/gimmicks/candleDlc.md): the base candle with the record taken from set.dat instead of the table:
# p0 group, p1 dest sprite, p2 snap (1 ceil / 2 floor, 64 px), p3 start anim, p4 record byte 3, p5 glow (size), p6 break effect (< 4), p7 front layer,
# p8 draw depth (f32, 20000: behind the regular candles at 20589.8), p9 bits: 1 / 2 record byte 4, 4 / 8 / 0x10 = the drop flags (bits 0 / 1 / 2).
func _add_candle_dlc(o: Dictionary) -> void:
	var p: Array = o.params
	var x := int(o.x)
	var y := int(o.y)
	var snap := int(p[2])
	if hit != null:
		if snap == 1:
			y = snap_ceil(x, y)
		elif snap == 2:
			y = snap_floor(x, y)
	var p9 := int(p[9])
	var glow := int(p[5])
	var fx := int(p[6])
	var c := Candle.new()
	c.entry = [int(p[0]), int(p[1]), int(p[3]), int(p[4]), (1 if (p9 & 1) != 0 else 0) | (2 if (p9 & 2) != 0 else 0), 1 if glow != 0 else 0, glow, fx if fx < 4 else 0]
	c.position = Vector2(x, y)
	c.z_index = DrawOrder.FRONT if int(p[7]) != 0 else DrawOrder.BG_OBJECT - 1   # layer 5, or the BG band behind the regular candles (depth 20000 < 20589.8)
	add_child(c)
	c.build()
	var flags := (p9 >> 2) & 7
	c.broke.connect(func(cd): _drop(cd, flags))
	candles.append(c)
	nodes_by_index[int(o.index)] = c

# candleRebirth (create 0x82383488; docs/gimmicks/candleRebirth.md; never placed in a shipped stage): the base candle (p0 snap group, p1 variant) that re-arms 10 s after
# each break until it has been broken more than p2 times, then rolls its drop (p3 item, p4 chance per mille; default item 7 at 500); no base drop. Failed-roll shot not built.
func _add_candle_rebirth(o: Dictionary) -> GimmickCandleRebirth:
	var p: Array = o.params
	var group := int(p[0])
	var x := int(o.x)
	var y := int(o.y)
	if hit != null:
		if group == 2:
			y = snap_floor(x, y)
		elif group == 1:
			y = snap_ceil(x, y)
	var c := Candle.new()
	c.z_index = DrawOrder.BG_OBJECT
	c.position = Vector2(x, y)
	c.entry = _candle_entry(group, int(p[1]))
	add_child(c)
	c.build()
	candles.append(c)
	var g := GimmickCandleRebirth.attach(c, p)
	g.rolled.connect(func(dropped, id):
		if dropped and not players.is_empty():
			var pl = c.breaker if is_instance_valid(c.breaker) else players[0]
			var pk := Pickup.new()
			pk.id = id
			pk.flags = 0
			pk.position = c.position
			pk.player = pl
			pk.players = players
			pk.hit = hit
			add_child(pk)
			pickups.append(pk))
	g.failed_shot.connect(_candle_grenade)
	return g

# Failed roll of a candleRebirth (0x82383600, candleRebirth.md "Failed-roll grenade", fix 2): a level-1 Grenade (factory 1 row 11) owned by the candle at the candle
# point, facing left when the burst x <= 0, hit-flag side bits cleared (& 0x3fffffff), velocity = unit(burst vector) x 0.5 px/s (the ctor throw velocity is overridden).
# The blast is a neutral attacker (GimmickCandleRebirth.NeutralBlast in stage.bones): hurts players (power 10, strong hit), never enemies (fix 3, CONFIRMED 2026-12-05).
func _candle_grenade(at: Vector2, left: bool, vec: Vector2) -> BelmontGrenade:
	var gr := BelmontGrenade.new()
	var id := BelmontSubweapons.GRENADE
	gr.setup(id - BelmontSubweapons.KNIFE, 1, -1 if left else 1, float(BelmontSubweapons.row_of(id).get("o0a", 0)), at)
	gr.set_meta("hit_flags", BelmontSubweapons.flags_of(id) & 0x3fffffff)
	if hit != null:
		var h := hit
		gr.is_solid = h.point
		gr.tile_type = func(p: Vector2) -> int: return BelmontShot.contact_type(h, p)
		gr.stage_hit = h
	add_child(gr)   # _ready runs the ctor (throw velocity), then the candle's velocity replaces it
	gr.vel = vec.normalized() * 0.5 if vec.length_squared() > 1e-5 else Vector2.ZERO
	var nb := GimmickCandleRebirth.NeutralBlast.make(gr, gr.power, BelmontSubweapons.flags_of(id) & 0x3fffffff)   # fix 3: the blast hurts players, never enemies
	add_child(nb)
	bones.append(nb)
	return gr

# ---- World events (roadmap M5/29): the inputs that change a gimmick (a player's attack on a candle-list entry, a press on a lever) go through act(),
# so every console applies the same input to its own copy of the gimmick (same code, same transitions, local side effects such as the drop for
# the local player). Solo: applied at once. Online: NetSession sets net_act; the host orders the events and broadcasts them.
var net_act: Callable = Callable()   # (node, kind, arg) -> void
var net_learn: Callable = Callable()   # host: (slot, glyph kind, seed) -> void; the maze's absorb on a remote copy (NetSession GLYPH)
func local_player() -> Node2D:
	if session != null and session.local_slot < players.size():
		return players[session.local_slot]
	return players[0] if not players.is_empty() else null

func act(node: Node, kind: String, arg := 0.0) -> void:
	if net_act.is_valid():
		net_act.call(node, kind, arg)
	else:
		apply_world(node, kind, arg, session.local_slot if session != null else 0)

func online() -> bool:   # an online session drives this stage (act() goes through the host)
	return net_act.is_valid()

func is_host() -> bool:
	return session == null or session.is_host()

## One generic relay for the gimmick net packets (M4/09 "Gimmick online relays"): the class posts act(self, "net", word) and every console's copy gets
## net_recv(word, sender slot) from the host's broadcast. The word is a small integer the class packs itself (exe packet layouts are M5/30: our own, INFERRED).
func net_send(node: Node, word: int) -> void:
	act(node, "net", float(word))

func hit_candle(c: Node, power: float, by: Node2D) -> void:   # every player attack on a candle-list entry (candles, break walls, attack switches)
	if net_act.is_valid():
		act(c, "hit", power)
	else:
		c.take_hit(power, by)

static func _message_bare(node: Node) -> bool:   # its message() needs no argument (a pressed lever, not an arena floor's impact)
	for d in node.get_method_list():
		if d.name == "message":
			return d.args.size() <= d.default_args.size()
	return false

func apply_world(node: Node, kind: String, arg: float, slot: int) -> void:
	if not is_instance_valid(node):
		return
	match kind:
		"hit":
			if node.has_method("take_hit"):
				node.take_hit(arg, players[slot] if slot >= 0 and slot < players.size() else null)
		"press":
			if _message_bare(node):
				node.message()
		"trigger":   # searchSwitch online relay (p3 != 0): every console's copy fires (vt+0x74 0x823a4e80)
			if node.has_method("net_trigger"):
				node.net_trigger()
		"boss":   # ironMaiden boss event 0x211 (Puppet Master, host AI): arg = the target's slot (M5/34)
			if node.has_method("boss_request") and int(arg) >= 0 and int(arg) < players.size():
				node.boss_request(players[int(arg)])
		"net":   # generic gimmick packet (net_send): the class decodes the word
			if node.has_method("net_recv"):
				node.net_recv(int(arg), slot)
		"take":   # survivalItem: the console that took the food tells the others (gimmick message 0x20f, net type 6, vt+0x74 0x823a7920): they remove their copy
			if node.has_method("net_take"):
				node.net_take()

# A node's address, identical on every console: ["c", index in candles] or ["n", set.dat object index]; [] = not addressable.
func world_id(node: Node) -> Array:
	var i := candles.find(node)
	if i >= 0:
		return ["c", i]
	for k in nodes_by_index:
		if nodes_by_index[k] == node:
			return ["n", int(k)]
	return []

func world_node(id: Array) -> Node:
	if id.size() != 2 or not id[0] is String or not (id[1] is int or (id[1] is float and is_finite(id[1]))):
		return null
	if id[0] == "c":
		return candles[int(id[1])] if int(id[1]) >= 0 and int(id[1]) < candles.size() else null
	return nodes_by_index.get(int(id[1]))

# ---- Enemy shots online (roadmap M5/29, generic: no class list). Puppet enemies run no AI, so a client never creates a shot. The host records every
# node an enemy spawns through spawn_shot / spawn_bone (track_shot); NetSession announces each one once (class script + the primitive script variables
# + transform, SHOT_NEW), streams position / rotation / dead (SHOTS) and tells the clients when it is gone (SHOT_DEL). A client builds the same class
# (`script.new()`, variables applied, added as the host's spawn wiring does, on the damage list when `harmful`), switches its own process off (the host
# drives it; avoids the client running AI-side logic without targets) and takes hits from it through its own PlayerDamage, like any shot.
var shots: Array = []              # host: [{id, node, owner (enemy), sent}]
var _shot_seq := 0
var net_shots := {}                # client: shot id -> node

const SHOT_OWNER := "shot_owner"   # meta: WeakRef of the enemy that fired it (+0xa4)

func track_shot(s: Node, owner_enemy: Node) -> void:
	s.set_meta(SHOT_OWNER, weakref(owner_enemy))
	# Only shots that can hurt (`harmful`) and whose script has a file (an inner class such as the spray particles cannot be rebuilt by path: the
	# client sees its own spray owner only) are streamed; cosmetic effects (the witch's sparkles: hundreds per second) stay local to the host.
	# M5/34: also shots with a box but no `harmful` flag (Malachi's shot, the Specter's lantern: puppet_audit listed them host-only).
	var scr = s.get_script()
	# M5/34: an inner class tagged with NetVisuals.tag_inner (the spray particles) is announced as "outer path#class".
	if not (("harmful" in s) or s.has_method("hit_rects")) or scr == null or (String(scr.resource_path).is_empty() and not s.has_meta(NetVisuals.INNER)):
		return
	shots.append({"id": _shot_seq, "node": s, "owner": owner_enemy, "sent": false})
	s.set_meta("net_shot", true)   # streamed by the shot stream: NetVisuals' world source leaves it alone
	_shot_seq += 1

static func _plain(v: Variant, depth := 0) -> bool:   # data only: no Object / Callable anywhere inside
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME, TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_RECT2, TYPE_COLOR, TYPE_VECTOR3, \
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_VECTOR2_ARRAY:
			return true
		TYPE_ARRAY:
			if depth > 2:
				return false
			for x in v:
				if not _plain(x, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			if depth > 2:
				return false
			for k in v:
				if not _plain(k, depth + 1) or not _plain(v[k], depth + 1):
					return false
			return true
	return false

func shot_state(s: Node) -> Dictionary:   # every plain script variable + the transform
	var d := {}
	for p in s.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = s.get(p.name)
			if _plain(v):
				d[String(p.name)] = v
	if s is Node2D:
		d["@pos"] = s.position
		d["@rot"] = s.rotation
		d["@scale"] = s.scale
		d["@z"] = s.z_index
	return d

func shot_by_id(id: int):   # may be a freed node (it removed itself on a hit): callers check is_instance_valid
	return net_shots.get(id)

# Client: build a host shot. Returns the node (null when the class cannot be loaded).
func spawn_net_shot(id: int, script_path: String, state: Dictionary) -> Node:
	if net_shots.has(id):
		return net_shots.get(id)
	var scr := NetVisuals.script_of_ref(script_path)   # a res:// path, or "outer path#class" for an inner-class shot
	if scr == null or not scr.can_instantiate():
		return null
	var s: Node = scr.new()
	for k in state:
		if not String(k).begins_with("@"):
			s.set(k, state[k])
	if s is Node2D:
		s.position = state.get("@pos", Vector2.ZERO)
		s.rotation = state.get("@rot", 0.0)
		s.scale = state.get("@scale", Vector2.ONE)
		s.z_index = int(state.get("@z", 0))
	add_child(s)
	s.set_process(false)
	s.set_physics_process(false)
	net_shots[id] = s
	if "harmful" in s:
		bones.append(s)
	return s

func remove_net_shot(id: int) -> void:
	var s = net_shots.get(id)
	net_shots.erase(id)
	if is_instance_valid(s):
		if "dead" in s:
			s.dead = true
		bones.erase(s)
		s.queue_free()

# ---- Gimmick state digest (roadmap M5/29, generic: no class list). The addressable nodes (world_id) in a fixed order (candles, then set.dat
# object index ascending) each have a primitive state = their script variables of type bool / int / String / Vector2(i) plus `visible`. The host
# sends the hash list every 2 s; a client whose hash differs asks for that node's vars and applies them (gimmick_vars_apply). Floats (timers,
# animation phases) are in the vars that get sent but NOT in the hash: they drift by design and would re-sync every time.
# A class whose other variables belong to each console's own player (the warp sequences) names the shared ones in `const NET_VARS`; only those and `visible` count.
func gimmick_addresses() -> Array:
	var ids: Array = []
	for i in candles.size():
		ids.append(["c", i])
	var keys := nodes_by_index.keys()
	keys.sort()
	for k in keys:
		ids.append(["n", int(k)])
	return ids

static var _vars_of := {}         # script -> names of its variables: a property list costs about 0.08 ms, the 2 s digest needs a hundred

## The script variables of `node`, base scripts included, in declaration order. The same for every object of a script.
static func script_vars(node: Object) -> PackedStringArray:
	var sc: Script = node.get_script()
	if sc == null:
		return PackedStringArray()
	if not _vars_of.has(sc):
		var names := PackedStringArray()
		for p in node.get_property_list():
			if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				names.append(p.name)
		_vars_of[sc] = names
	return _vars_of[sc]

func gimmick_vars(node: Object, with_floats := true) -> Dictionary:
	var d := {"visible": node.visible if "visible" in node else true}
	var sc: Script = node.get_script()
	var shared: Variant = sc.get_script_constant_map().get("NET_VARS") if sc != null else null
	for name in script_vars(node):
		if shared != null and not shared.has(name):
			continue
		var v = node.get(name)
		match typeof(v):
			TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_VECTOR2I, TYPE_STRING_NAME:
				d[name] = v
			TYPE_FLOAT, TYPE_VECTOR2:
				if with_floats:
					d[name] = v
	return d

func gimmick_digest() -> PackedInt64Array:   # one hash per address of gimmick_addresses()
	var out := PackedInt64Array()
	for id in gimmick_addresses():
		var n := world_node(id)
		out.append(hash(var_to_bytes(gimmick_vars(n, false))) if n != null else 0)
	return out

func gimmick_vars_apply(node: Object, vars: Dictionary) -> void:
	if not is_instance_valid(node):
		return
	var own := gimmick_vars(node)
	for k in vars:
		if k == "visible":
			if "visible" in node:   # plain Node gimmicks (balance) have none
				node.visible = bool(vars[k])
		elif own.has(k) and typeof(own[k]) == typeof(vars[k]):
			node.set(k, vars[k])
	if node.has_method("net_vars_applied"):
		node.net_vars_applied()
	if node is CanvasItem:
		node.queue_redraw()

# Gimmicks that react to the LOCAL player only (their trigger reads local input or an action state a copy does not have: warp mirror, search switch).
func localize_gimmicks() -> void:
	var lp := local_player()
	for n in get_children():
		if "local_only" in n and n.local_only and "players" in n:
			n.players = [lp]

# Candle drop (ATTACK_AND_CANDLES.md): breaker P = the player whose attack broke the candle (credited); heart mode if MP < max MP. Gold Ring / Heart Brooch counts: 0 until equipment exists.
var drop_rng := RandomNumberGenerator.new()
var pickups: Array = []
func _drop(c: Node2D, flags: int) -> void:
	if players.is_empty():
		return
	var p = c.breaker if is_instance_valid(c.breaker) else players[0]   # fallback only for breaks without a known attacker
	if net_act.is_valid():
		p = local_player()   # online: every console drops for its own player (V's loot rule: everyone rolls their own, FACTS Co-op)
	var heart_mode: bool = (flags & 4) == 0 and p.mp < p.max_mp
	var pk := Pickup.new()
	var st: Dictionary = p.get("equip_stat") if p.get("equip_stat") is Dictionary else {}   # Gold Ring (stat 0x0b) / Heart Brooch (0x12) counts, 0x82382af8 / 0x82382ba0
	pk.id = Pickup.roll(flags, heart_mode, int(st.get(0x0b, 0)), int(st.get(0x12, 0)), drop_rng)
	pk.flags = 0   # 0x82377e78(x, y, id, 0)
	pk.position = c.drop_point() if c.has_method("drop_point") else c.position   # the drop point +0x144 (centre of the hit rect / box 0), not the origin
	pk.player = p
	pk.players = players
	pk.hit = hit
	add_child(pk)
	pickups.append(pk)

const Candle := preload("res://stage/stage_candle.gd")   # moved out of this file (M10 P4)
const BossDoorCollider := preload("res://stage/stage_boss_door_collider.gd")
const BossDoor := preload("res://stage/stage_boss_door.gd")
const Zone := preload("res://stage/stage_zone.gd")

func _add_boss_door(o: Dictionary) -> void:
	var f: Dictionary = o.fields
	var is_ceil: bool = f.snap == "ceiling"
	var x := int(o.x)
	var y := snap_ceil(x, int(o.y)) if is_ceil else snap_floor(x, int(o.y))
	var s := BossDoor.new()
	s.texture = load(GIM + "shutter/shutter_boss.png")
	s.centered = false
	s.position = Vector2(x, y)   # INFERRED anchor: left edge on the tile column x >> 4 (set.dat x is tile aligned: 3072 = 192 * 16)
	s.hit = hit
	s.tx = x >> 4
	s.ty0 = y
	s.ceil = is_ceil
	s.hold = float(f.p1) if float(f.p1) >= 0.0 else 0.0
	s.tex_h = s.texture.get_height()
	s.set_meta("index", int(o.index))
	s.z_index = DrawOrder.layer_depth(3, 20196.608)   # [0x82921bdc] = 20196.608 (read 2026-11-16): layer 3, in front of the players and enemies, below enemy bone shots
	add_child(s)
	s.collider = BossDoorCollider.new()
	s.collider.door = s
	add_child(s.collider)
	if hit != null:
		hit.movers.append(s.collider)
	s._apply()
	boss_doors.append(s)
	nodes_by_index[int(o.index)] = s

func open_door(s: Sprite2D) -> void:
	s.force_open()

# footSwitch (gimmick_switch.gd). Children (set.dat `+` parent) get message 0x20a(pressed) when p0 != 0.
func _add_foot_switch(o: Dictionary) -> void:
	var sw := FootSwitch.new()
	var x := int(o.x)
	sw.position = Vector2(x, snap_floor(x, int(o.y)))   # the shared snap helper climbs a 2-row floor to its top (replaces the INFERRED snap_floor_top)
	sw.p0 = bool(o.fields.p0)
	sw.latch = bool(o.fields.p1)
	add_child(sw)
	sw.build()
	foot_switches.append(sw)
	nodes_by_index[int(o.index)] = sw
	sw.set_meta("index", int(o.index))

func _index(o: Dictionary, n: Node) -> Node:
	nodes_by_index[int(o.index)] = n
	return n

func _link_children() -> void:
	for o in data.get("objects", []):
		if o.parent == null or not nodes_by_index.has(int(o.parent)) or not nodes_by_index.has(int(o.index)):
			continue
		var par = nodes_by_index[int(o.parent)]
		var ch = nodes_by_index[int(o.index)]
		if par is GimmickLight and ch.has_method("message_point"):   # light 0x206 {point} / 0x20a {side} to its warpFrame children
			par.attach(ch)
			continue
		if par is LeverSwitch and ch is GimmickLight:   # the lever's 0x20a(byte) reaches the lamp with the lever as the remembered sender (0x20b / 0x20c lock)
			par.toggled.connect(func(on): ch.message(on, par))
			continue
		if par is FootSwitch and par.p0 and ch is BossDoor:
			par.toggled.connect(ch.message)
		elif par is LeverSwitch and ch.has_method("message"):   # switch 0x823a82d0: 0x20a(byte) to every child
			par.toggled.connect(ch.message)
			if ch is GimmickShutterH:   # 0x20b / 0x20c to the parent lever (lock while it moves)
				ch.started.connect(par.lock)
				ch.finished.connect(par.unlock)
			if ch is GimmickDrawBridge:   # drawBridge 0x20b (move start) / 0x20c (done-notify 0x823b0ea8) to the sender lever
				ch.started.connect(par.lock)
				ch.finished.connect(par.unlock)
			if ch is GimmickElevator:   # elevator 0x20b (state 1 -> 2) / 0x20c (state 7) to the sender lever: lock while the car runs
				ch.started.connect(par.lock)
				ch.finished.connect(par.unlock)
			if ch is GimmickHammer:
				ch.lever = par   # the hammer flips the lever back with 0x20a byte 0 after a full reset
		elif par is FootSwitch and par.p0 and ch is GimmickSearchLight:
			par.toggled.connect(ch.message)   # 0x20a(byte) to the lamp (handler 0x823c15b0)
		elif par is GimmickEnemySwitch:
			par.children.append(ch)   # enemySwitch -> 0x209 / 0x20a to every child (0x8238f3c0)
		elif par is FootSwitch and par.p0 and ch is GimmickCeiling:
			par.toggled.connect(ch.message)   # 0x20a(byte) -> trigger (handler 0x8239d640; byte 0 ignored)
		elif par is FootSwitch and par.p0 and ch is GimmickFirePillar:
			par.toggled.connect(ch.message)   # 0x20a(byte) to the pillar
		elif par is GimmickBreakWall and ch is GimmickEraseWall:   # break wall -> 0x209 to the erase wall
			par.toggled.connect(ch.message)
		elif par is GimmickHammer and ch is GimmickAttackSwitch:   # the gear: 0x209 per hit to the hammer
			ch.triggered.connect(par.hit_gear)
		elif par is GimmickSearchSwitch and ch is GimmickLightningWeather:   # searchSwitch 0x209 at the trigger: the storm stops for good
			par.triggered.connect(ch.stop)
		elif par is GimmickSluice and ch is GimmickSluiceWater:   # sluice -> 0x209 to the water
			par.opened_gate.connect(ch.message)

func _add_zone(z: Dictionary) -> void:
	if not session.mode_allows(int(z.mode)):
		return
	if not CLASSES.has(z.name):
		skipped[z.name] = skipped.get(z.name, 0) + 1
		return
	var zone := Zone.new()
	zone.z = z
	zone.spawned = int(z.pool)
	var dir := _enemy_dir(z.name)
	var json = _enemy_json(dir, z.name)
	if json == null:
		return
	for i in int(z.pool):
		if enemy_count >= MAX_ENEMIES:
			break
		var e: EnemyBase = CLASSES[z.name].new()
		if z.name == "medusa":   # the head places itself on a zone edge in its hidden state; MedusaZone.add_to activates it (stage-load broadcast 0x8224ce60) with a zero rect until the wake
			e.position = Vector2(float(z.x0), float(z.y0))
			e.active = false
		else:
			_place_in_zone(e, z)
		add_child(e)
		e.n_players = session.scaling_players()
		e.scaling_fn = session.scaling_players
		e.stat_f = boss_stat_floats() if e.boss else normal_stat_floats()
		e.setup(dir, json, session.nearest_player(e.position), hard)
		e.hit = hit
		if "floor_below" in e:
			e.floor_below = _floor_below
		if "room_at" in e:
			e.room_at = _room_at
		if "param" in e:   # zone byte enemyParam -> class param (vt+0x4c, as set.dat; INFERRED same path); imp: 0 = hidden, range 256
			e.param = int(z.get("enemyParam", 0))
		if "spawn_shot" in e:
			e.spawn_shot = func(s) -> void:
				if s is Node:
					track_shot(s, e)
					add_child(s)
					if "harmful" in s:   # effects without a box (the witch's broom sparkle) stay off the damage list
						bones.append(s)
		if "zone_rect" in e:   # zombie zone walk rect (+0xf384..+0xf390, INFERRED = zone rect)
			e.has_zone = true
			e.zone_rect = Rect2(float(z.x0), float(z.y0), float(z.x1) - float(z.x0), float(z.y1) - float(z.y0))
		zone.members.append(e)
		enemy_count += 1
	if z.name == "medusa":   # zone class 0x821e2d18 (medusa_zone.gd)
		zone.driver = MedusaZone.add_to(self, z, zone.members, players, session.coop)
	zones.append(zone)

# Classes dropped by the generic first-frame drop (BodyProbe.exe_drop): class -> probe point y relative to the origin in Godot coordinates (= the
# body box bottom, INFERRED +-1). syoku: bulb box bottom = frame 0 box (canvas y 20..52, pivot y 24) + the part offset (0, -28) (0x82921238) = 0 (the real OPD pivot since 2026-11-02; the old centred-on-the-box sprite placement gave +16);
# succ: body box bottom + 3 (Init 0x82355b48) is already inside origin_shift (feet = body box bottom, INFERRED), so 0 here, else he hangs 3 px up; sakyu: rect 9 with y1 forced to 0 (Init 0x82347758) -> the origin.
# sf_une: Init 0x82354b68 = bud box (frame 0, canvas y 60..66, pivot 63) with y0 / y1 -1 -> y1 = 2 -> 0x82243b90 (probe = y1 - 1), no +0x11d write; origin_shift (-63, -63) = the frame pivot on the position, position.y = surface - 2 (the bud bottom row on the floor row).
# eye: Init 0x822cc198 calls 0x82243b90 with the rect (-7, -7, 7, 7) only when the set.dat param != 2 (param 2 = wandering eye: no probes, no drop); no +0x11d write -> probe = box bottom 7 (the origin is the body box centre).
# asyu: Init 0x8225ff18 registers frame 0x2b box 0 with the bottom - 1: rect (-6, -56, 6, -1) -> box bottom -1 (probe y -2); the wall objects keep their own 5 px floor search (EnemyAsyu._home).
# frank: Init 0x82314f70 registers the frame-0 box rect (-12, -88, 12, 0) (+0x11d stays 1): feet probe y -1 = the Godot position - 1 -> 0; the set.dat point is the feet (exe point = Godot position).
# minoHD: Init 0x82336fb8 = body box 0 (pivot (64, 88): y -29..37) moved 3 px down -> probe y 39 = 1 px above Godot's feet (canvas 128) -> 0.
# ya_skl: Load sets +0x11d, Init 0x8236ce48 -> 0x82243b08(this, 0) = probe at body box 0 bottom - 1 = 1 px above the feet -> 0; the ray starts at the exe point (the pivot, 19 px above the feet), EXE_RAY_DY.
# axe_am: Init 0x822f28d8 adds floor probes (0, 24) (-8, 24) (10, 24) with 0x82243ac0 (no +0x11d write): probe 24 below part 0 = 1 px above Godot's
# feet (part 0 + 25) -> 0, like minoHD; the ray starts at the exe point (part 0), EXE_RAY_DY.
const EXE_DROP := {"YA_SK7": 0.0, "mimi00": 0.0, "syoku": 0.0, "succ": 0.0, "sakyu": 0.0, "sf_une": 2.0, "eye": 7.0, "minoHD": 0.0, "axe_am": 0.0, "ya_skl": 0.0, "matan0": 0.0, "grasha": 0.0, "cyupa": 0.0, "snip0": 0.0, "fu_sg": 0.0, "halfh": 37.0, "buer": 22.0, "disk00": 0.0, "mum": 0.0, "evil": 39.0, "pros": 0.0, "frank": 0.0, "asyu": -1.0}
# Classes whose exe point sits above the Godot position: the 100 px ray starts there (Godot y + value).
const EXE_RAY_DY := {"axe_am": -25.0, "ya_skl": -19.0, "cyupa": -25.0, "fu_sg": -16.0}

# Classes whose Init skips the probe call for some set.dat params (-> +0x1b0 = 0, no first-frame drop): class -> param value without the drop.
const EXE_NO_DROP_PARAM := {"eye": 2}

## Glasya's probe is one pixel above its origin. The floor correction
## cancels that pixel on hits, but a missed ray has no floor correction.
static func spawn_drop_y(stage_hit: StageHit, origin: Vector2, enemy_name: String) -> float:
	var start: Vector2 = origin + Vector2(0, EXE_RAY_DY.get(enemy_name, 0.0))
	return BodyProbe.exe_drop(stage_hit, start, EXE_DROP[enemy_name], 1.0 if enemy_name == "grasha" else 0.0)

static func exe_drops(en: Dictionary) -> bool:
	return EXE_DROP.has(en.name) and not (EXE_NO_DROP_PARAM.has(en.name) and int(en.get("param", 0)) == EXE_NO_DROP_PARAM[en.name])

# set.dat enemies (32 B, docs/STAGES.md): name, x, y, flip -> facing (-1 for 0, +1 for 1), mode filter as objects. `param` goes to the class
# (vtable +0x4c, per class, not traced): ignored. Classes not implemented are counted in `skipped`.
func _add_static_enemy(en: Dictionary) -> void:
	if not session.mode_allows(int(en.mode)) or enemy_count >= MAX_ENEMIES:
		return
	if boss_skipped and en.name in BOSS_NAMES:
		return
	if not STATIC_CLASSES.has(en.name):
		skipped[en.name] = skipped.get(en.name, 0) + 1
		return
	var dir := _enemy_dir(SPRITE_OF.get(en.name, en.name))
	var json = _enemy_json(dir, en.name)
	if json == null:
		return
	if SPRITE_OF.has(en.name):   # own EnemyParam row, borrowed sprite set
		json = json.duplicate(true)
		json.stats = _param_stats(en.name)
	var e: EnemyBase = STATIC_CLASSES[en.name].new()
	e.set_meta("set_name", en.name)   # the class name (+0x30) the DLC enemy link searches for (host 0x8225aba0)
	if "find_enemy" in e:
		e.find_enemy = _find_enemy
	if "param" in e and en.has("param"):
		e.param = int(en.param)
	e.position = Vector2(int(en.x), int(en.y))
	e.facing = 1 if int(en.flip) != 0 else -1
	e.hit = hit
	if "fafni_floors" in e:   # Gergoth: the fafniFloor objects he breaks (enemy_gergoth.gd)
		e.fafni_floors = fafni_floors
	if "beam_row" in e and hit != null:   # Gergoth's state 6 beam traces its band like Soma's Gergoth soul
		e.beam_row = hit.beam_row
	if e is EnemyMinotaur:   # walls / ground are the base terrain probes of Init (BT-2); Init runs on the set.dat point, before the first-frame drop
		e.init_pos = e.position   # Init (anim 1 start time) runs on the set.dat point, before the first-frame drop
	if e is EnemyAxeKnight:   # Init 0x822f28d8: y = set.dat y - 24 (0x821f8ee0) before the drop; the exe point is part 0 (Godot position - PART0)
		e.init_pos = Vector2(int(en.x), int(en.y) - 24)
		e.position = e.init_pos - EnemyAxeKnight.PART0
	if e is EnemySkeleton:   # the set.dat point is the exe position = the frame pivot, 19 px above the feet (Godot position); Init 0x82243b08 probes the body box bottom - 1 -> EXE_DROP
		e.position.y += EnemySkeleton.FEET_BELOW
	if e is EnemyNovaSkeleton:   # same frame set as the Skeleton: the set.dat point is the exe position = the frame pivot (69, 77), 19 px above the feet; Init 0x822ea548 -> 0x82243b08(this, 0) -> EXE_DROP
		e.position.y += EnemyNovaSkeleton.FEET_BELOW
		e.staged = true   # the stage runs the exe first-frame drop (EXE_DROP["YA_SK7"] = 0)
	if e is EnemyCaveTroll:   # the set.dat point is the exe position = the frame pivot (81, 39), 25 px above the feet; Init 0x822fd578 -> 0x82243b08(this, 0) = body box 0 bottom - 1 (1 px above the feet) -> EXE_DROP
		e.position.y += EnemyCaveTroll.FEET_BELOW
		e.staged = true
	if e is EnemySkeletonGunman:   # the set.dat point is the exe position = the frame pivot (102, 24), 16 px above the feet; Init 0x822e2538 registers the floor probe (0, box bottom - 1) -> EXE_DROP
		e.position.y += EnemySkeletonGunman.FEET_BELOW
	if e is EnemyDeadWarrior:   # the set.dat point is the exe position = the frame pivot (75, 67); Init 0x8232e910 -> 0x82243b08(this, 0) = body box 0 bottom - 1 -> EXE_DROP 37 (box bottom below the pivot)
		e.staged = true
	if e is EnemyDiscArmor:   # the set.dat point is the exe position = the frame origin at the feet (pivot (0, 0)); Init 0x822dabc8 floor probe (0, box bottom - 1 = 0) -> EXE_DROP 0
		e.staged = true
	if e is EnemyBuer:   # the set.dat point is the exe position = the ball centre (frame 0 pivot); Init 0x822c97d8 floor probe (0, 22) -> EXE_DROP 22
		e.staged = true
	if e is EnemyLerajie:   # frame pivot (0, 0): the set.dat point is the feet; Init 0x822e3d60 probes box 0 bottom - 1 -> EXE_DROP
		e.staged = true
	if e is EnemyFleaman:   # the set.dat point is the exe position = the frame pivot (75, 50), 11 px above the feet; the class drops itself in state 0 (modes 0 / 1)
		e.position.y += EnemyFleaman.FEET_BELOW
	if e is EnemyMerman:   # the set.dat point is the exe position = the frame pivot (79, 33), 27 px above the feet; Init 0x822df398 tests the water at the head there
		e.position.y += EnemyMerman.FEET_BELOW
	if exe_drops(en) and hit != null:   # base first-update drop 0x82240cb0 (+0x11d = 1): 100 px ray from the origin, probe point on the surface
		e.position.y = spawn_drop_y(hit, e.position, en.name)
	if "spawn_bone" in e:
		e.spawn_bone = func(b: Node2D) -> void:   # EnemyBone (skeleton) or EnemyAxe (axe knight)
			if "is_solid" in b: b.is_solid = hit.point
			if "wall_hit" in b: b.wall_hit = func(p: Vector2) -> bool: return BodyProbe.wall_side(hit.point, p)
			if "type_at" in b: b.type_at = func(p: Vector2) -> int: return hit.type_at(int(floor(p.x)) >> 4, int(floor(p.y)) >> 4)   # 0x823c2230
			if "targets" in b: b.targets = all_enemies   # a deflected bone hits enemies (0x8249e568)
			track_shot(b, e)
			add_child(b)
			bones.append(b)
	if "floor_below" in e and not ("zone_rect" in e):   # moldy corpse: walk edge probe (0x82330b90)
		e.floor_below = _floor_below
	if "is_solid" in e:
		e.is_solid = hit.point
	if "crawl_solid" in e:   # spittle bone: also follows one-way ledge plates
		e.crawl_solid = hit.crawl_point
	if "is_water" in e:   # type 8 water colliders of sluiceWater (0x823c4300 mask 8; there are no type 8 tiles in the hit grid)
		e.is_water = func(p: Vector2) -> bool:   # + tile bit 0x08, plain t & 8 (Merman probe 0x822e1368, no slope test)
			for w in waters:
				if w.is_water(p): return true
			return (hit.tile_px(int(floor(p.x)), int(floor(p.y))) & 8) != 0
	if "water_top" in e:   # Merman water level follow 0x822e1b00: surface of the sluiceWater volume holding a point (NAN = none)
		e.water_top = func(p: Vector2) -> float:
			for w in waters:
				var y: float = w.water_top(p)
				if not is_nan(y): return y
			return NAN
	if "water_rects" in e:
		e.water_rects = water_volumes
	if "spawn_shot" in e:   # enemy shots join the bones list (player_damage.gd reads hit_rects())
		e.spawn_shot = func(s) -> void:
			if s is Node:
				track_shot(s, e)
				add_child(s)
				if "harmful" in s:   # effects without a box (the witch's broom sparkle) stay off the damage list
					bones.append(s)
	if "register_child" in e:   # Menace: the 5 LastBomb objects he creates join the stage enemy list (player hits / contact, docs/enemies/LastBomb.md)
		e.register_child = func(b: Node) -> void: static_enemies.append(b)
	if "room_at" in e:
		e.room_at = _room_at
	if "stage_size" in e and hit != null:   # Death: the stage size in px (bounds before the wake-up: 64 px inside the edges)
		e.stage_size = Vector2(hit.w * 16.0, hit.h * 16.0)
	if "players" in e and (e is EnemyAsyu or e is EnemyBrauner or e is EnemyDeath or e is EnemyDracula or e is EnemyDllBase or e is EnemyGergoth):   # Gergoth: player guard regions stop the beam; Astarte: the charm targets every player; Brauner: the arena entry test; DLL enemies: the host player record list
		e.players = players
	if e is EnemyBase:   # the touch switch asks for every player and his attacks, not only the target
		e.touch_players = players
		e.touch_attacks = player_attacks
	if "on_se" in e:   # enemy sounds at the enemy position (fleaman 0x9a/0xab, merman 0x9b/0x38)
		e.on_se = func(id: int, p: Vector2) -> void: SePlayer.play(id, p)
	add_child(e)
	e.n_players = session.scaling_players()
	if e.boss and focus_enemy == null:
		focus_enemy = e
	e.stat_f = boss_stat_floats() if e.boss else normal_stat_floats()   # set.dat floats [3..5] with obj+0xec else [0..2] (0x82240538): normal file / _set_hard.dat (Dracula Hard: x2 HP / ATK / DEF per form)
	e.setup(dir, json, session.nearest_player(e.position), hard)
	if e.has_method("seed_stream"):   # Dullahan: own stream G + id + 1; id = 1 + the set.dat list position (same order on every console; stands in for the manager's handle 0x825beae8)
		e.seed_stream(world_seed, static_enemies.size() + 1)
	static_enemies.append(e)
	if en.name in BOSS_NAMES or e.boss:
		if boss == null:
			boss = e
		bosses.append(e)
		if "maiden_points" in e:   # Puppet Master: the Iron Maiden objects are his anchors (set.dat param[1] != 0 = boss-room maiden); the gimmick itself is not built
			for m in iron_maidens:
				m.boss = e
				e.maiden_points.append({"pos": m.position, "flag": m.boss_room, "node": m})
	# No stage-start `arm()` (exe vt+0x54 30 s wake clock): V 2026-10-24, Gergoth wakes on a hit or when a player enters his room (enemy_gergoth.gd).
	enemy_count += 1
	if e is EnemySkeletonGunman:   # vt+0x4c 0x822e2198: a param 0 gunman makes two more (params 1, 2) behind it
		for m in EnemySkeletonGunman.mates(en):
			_add_static_enemy(m)
	if e.has_method("make_stack"):
		hit.movers.append(e.column())   # Bone Pillar: the set.dat entry builds the skulls above it; one solid column for the whole pillar (driver 0x82328998)
		var stack: Array = e.make_stack()
		e.link_stack(stack)
		for s in stack:
			add_child(s)
			s.n_players = session.scaling_players()
			s.stat_f = normal_stat_floats()
			s.setup(dir, json, e.target, hard)
			static_enemies.append(s)
			enemy_count += 1

# Debug-only stand-in (V 2026-10-26): a boss chest beside start point 0 so an empty stage can be finished. Not a set.dat object.
func _add_debug_boss_chest() -> void:
	var sp := start_point(0)
	if sp == Vector2.INF:
		return
	var fy := debug_chest_floor(int(sp.x), int(sp.y))   # same floor search as main._stage_spawn
	var cx := int(sp.x) - 48
	if fy >= 0:
		for dx in [-48, 48, -32, 32, -64, 64, -24, 24, -80, 80, -96, 96]:   # nearest x with a floor at the spawn height, 48 px left preferred
			var y := debug_chest_floor(int(sp.x) + dx, fy - 1, 2)
			if y == fy:
				cx = int(sp.x) + dx
				break
	var o := {"x": cx, "y": fy if fy >= 0 else int(sp.y), "mode": 0, "fields": {"type": GimmickChest.BOSS, "p1": 1, "p2": -1, "p3": -1, "pairs": []}}
	boss_chest = GimmickChest.add_to(self, o)
	boss_chest.set_dormant(false)   # debug stand-in: stands by the spawn from the start

# first y in y0..y0+span with empty above and non-empty below at x (main._stage_spawn rule), else -1
func debug_chest_floor(x: int, y0: int, span := 32) -> int:
	for py in range(y0, y0 + span + 1):
		if hit.type_at(x >> 4, (py - 1) >> 4) == 0 and hit.type_at(x >> 4, py >> 4) != 0:
			return py
	return -1

func _add_chest(o: Dictionary) -> void:
	var c := GimmickChest.add_to(self, o)
	if c.type == GimmickChest.MIMIC:   # init 0x823a87a0: type 6 -> 0x8224c478("mimi00", chest x, snapped floor y, flag p1 != 0), handle +0x160 (when +0x164 < 500)
		var n := static_enemies.size()
		var f: Dictionary = o.get("fields", {})
		_add_static_enemy({"name": "mimi00", "x": int(c.position.x), "y": int(c.position.y), "flip": 1 if int(f.get("p1", 0)) != 0 else 0, "mode": int(o.get("mode", 0))})
		if static_enemies.size() > n and static_enemies[n] is EnemyMimic:
			c.mimic = static_enemies[n]
	if c.type == GimmickChest.BOSS and hit != null:   # dormant until the boss dies (boss != null) or a player enters its room (no boss)
		boss_chest = c
		boss_room = _room_at(c.position + Vector2(0, -8))   # a point just above the floor line
		c.set_dormant(true)

# Debug-only (V 2026-11-13): a second boss chest before the arena (debug_end_chest.gd spot search), opened = stage clear like the real one.
func _add_debug_end_chest() -> void:
	var seeds: Array = [start_point(0)]
	for s in data.get("spawns", []):
		seeds.append(Vector2(int(s.x), int(s.y)))
	for o in data.get("objects", []):
		if o.name == "treasureBox" and int(o.fields.type) != GimmickChest.BOSS:
			seeds.append(Vector2(int(o.x), int(o.y)))
	if seeds[0] == Vector2.INF:
		return
	# arena target: the boss, or without a boss class (00_11) the real boss chest, which stands in the arena room (INFERRED)
	var target: Vector2 = boss.position if boss != null else Vector2(boss_chest.position.x, boss_chest.fall_target)
	var anchor := Vector2.INF   # the boss door nearest the target (within 700 px): the chest stands outside it
	for d in data.get("objects", []):
		if d.name == "bossDoor" and Vector2(d.x, d.y).distance_to(target) < minf(700.0, anchor.distance_to(target) if anchor != Vector2.INF else 700.0):
			anchor = Vector2(d.x, d.y)
	var r := DebugEndChest.find(hit, seeds, target, anchor)
	if r.pos == Vector2.INF:
		return
	var o := {"x": int(r.pos.x), "y": int(r.pos.y), "mode": 0, "fields": {"type": GimmickChest.BOSS, "p1": 1, "p2": -1, "p3": -1, "pairs": []}}
	debug_chest = GimmickChest.add_to(self, o)
	debug_chest.set_dormant(false)
	debug_chest.set_meta("debug_tool", true)
	debug_chest.z_index = DrawOrder.GIMMICK   # added after the gimmick z loop in setup: draw like the other chests
	var l := Label.new()
	l.text = "DEBUG: end stage"
	l.add_theme_font_size_override("font_size", 8)
	l.position = Vector2(-32, -72)
	l.z_index = DrawOrder.EFFECT
	debug_chest.add_child(l)

func _wake_boss_chest() -> void:
	for p in players:
		if is_instance_valid(p) and _room_at(p.position + Vector2(0, -8)) == boss_room:
			boss_chest.appear()
			return

# No boss (DECISIONS 2026-10-24): only Gergoth breaks the arena floors (fafniFloor message 0x207), so without him the way down to the chest
# would stay shut. When a player first enters an arena room, every fafniFloor above the chest cracks and falls as if broken from above (byte 0);
# the floor the boss chest stands on (stage00_00: y 1776) stays, so the chest does not float.
func _break_arena_floors() -> void:
	if arena_rooms.is_empty():
		for f in fafni_floors:
			arena_rooms[_room_at(f.rect().get_center())] = true
		if boss_chest != null:
			arena_rooms[boss_room] = true
	for p in players:
		if is_instance_valid(p) and arena_rooms.has(_room_at(p.position + Vector2(0, -8))):
			arena_floors_broken = true
			for f in fafni_floors:
				if not _holds_chest(f):
					f.message(0, f.rect().get_center())
			return

func _holds_chest(f) -> bool:
	if boss_chest == null:
		return false
	var r: Rect2 = f.rect()
	return boss_chest.position.x >= r.position.x and boss_chest.position.x <= r.end.x and absf(boss_chest.fall_target - r.position.y) <= 16.0   # the chest stands (will stand) on the floor at its fall target

func all_enemies() -> Array:
	var out := static_enemies.duplicate()
	for z in zones:
		out.append_array(z.members)
	if StageSession.survival():   # Survival PvP: the other players' copies are targets of this console's attacks (stage/pvp_target.gd)
		out.append_array(pvp_targets)
	return out

var pvp_targets: Array = []   # PvpTarget per remote slot (Survival only, made by NetSession.attach)

func set_pvp_targets(list: Array) -> void:
	for t in pvp_targets:
		if is_instance_valid(t):
			t.queue_free()
	pvp_targets = list
	for t in list:
		add_child(t)

## Zone clear 0x8224c2b0 (DRA3.md "RE pass 7" Z, run after Dracula's death sets enemy manager +0x2b8): every zone object gets +0x17 = 1 (removable) and the zone vector is emptied, so the
## members already alive are removed and nothing respawns. Returns the number of zones dropped.
func clear_zones() -> int:
	var n := zones.size()
	for zone in zones:
		for e in zone.members:
			if is_instance_valid(e):
				e.removed = true
				e.visible = false
				e.active = false
		if zone.driver != null and is_instance_valid(zone.driver):
			zone.driver.queue_free()
		zone.members.clear()
		zone.waits.clear()
	zones.clear()
	return n

# Zone spot (generic zone class update 0x82249ef8, ENEMY_AI.md "Zones", CONFIRMED): a random point of the rect; ONLY with zone byte 10 set (z.b10 != 0) the point goes to the floor
# (inside a floor: lifted by the floor probe, else a line probe `probe` px down: 512 first placement, 256 respawn; no hit: the raw point); byte 10 clear = the raw point.
func _zone_point(z: Dictionary, probe: int) -> Vector2:
	return _zone_drop(z, _zone_raw(z), probe)

func _zone_raw(z: Dictionary) -> Vector2:
	var x := randf_range(float(z.x0), float(z.x1))
	var y := randf_range(float(z.y0), float(z.y1))
	return Vector2(x, y)

func _zone_drop(z: Dictionary, pt: Vector2, probe: int) -> Vector2:
	if int(z.b10) != 0 and hit != null:
		pt.y = BodyProbe.drop_to_floor(hit.point, Vector2(int(pt.x), int(pt.y)), probe, 64)
	return pt

# Respawn spot, picked when the member is removed (not at the reset): up to 9 RAW picks (before the floor drop), a pick within 64 px of a player point inside the zone rect is
# rejected (solo: the local player when inside; online: every player inside). All 9 rejected: the 9th pick stays. The chosen pick is then dropped with the 256 px probe.
# Player point = 0x824486b8: world position + DLL draw offset. CONFIRMED 0x82249ef8 (STAGES.md "Stage values settled").
const ZONE_PICKS := 9
const ZONE_PLAYER_CLEAR := 64.0
func _zone_respawn_spot(z: Dictionary) -> Vector2:
	var near: Array = []
	var who: Array = players if (session != null and session.coop) else [local_player()]
	for p in who:
		if p == null or not is_instance_valid(p):
			continue
		var pp: Vector2 = p.position
		if p is Player:
			pp += p.draw_offset
		if pp.x >= float(z.x0) and pp.x <= float(z.x1) and pp.y >= float(z.y0) and pp.y <= float(z.y1):
			near.append(pp)
	var spot := Vector2.ZERO
	for i in ZONE_PICKS:
		spot = _zone_raw(z)
		var ok := true
		for pp in near:
			if spot.distance_to(pp) < ZONE_PLAYER_CLEAR:
				ok = false
				break
		if ok:
			break
	return _zone_drop(z, spot, 256)

func _place_in_zone(e: EnemyBase, z: Dictionary, spot := Vector2.INF) -> void:
	e.position = spot if spot != Vector2.INF else _zone_point(z, 512)
	if z.name == "mum" and hit != null:   # base first-update drop 0x82240cb0 (Init 0x8233be48 probes frame 1 box 0): 100 px ray from the origin
		e.position.y = BodyProbe.exe_drop(hit, e.position, EXE_DROP["mum"])

func _floor_below(p: Vector2, length: float) -> bool:
	for d in range(0, int(length) + 1, 2):
		var t := hit.type_at(int(p.x) >> 4, (int(p.y) + d) >> 4)
		if t != 0 and t != 4 and t != 1:
			return true
	return false

# Host callback +0x4474 = 0x8225aba0 (docs/DLC_ENEMIES.md "Enemy link"): the entities of the room at the point whose region meets the rect point +- 1
# (0x823c5098, mask 0x40000008), at most three looked at, skipping `me`; the first live enemy (+0x1d2 == 0) whose class name equals `name`. Region = the
# enemy's boxes, or its position when it has none (INFERRED: the entity region list is not read).
func _find_enemy(name: String, pt: Vector2, me: Node) -> Node2D:
	var r := Rect2(pt - Vector2.ONE, Vector2(2, 2))
	var seen := 0
	for e in static_enemies:
		if e == me or not is_instance_valid(e) or e.removed:
			continue
		var bs: Array = e.boxes() if e.has_method("boxes") else []
		var meets := false
		for b in bs:
			if b.intersects(r):
				meets = true
		if bs.is_empty():
			meets = r.has_point(e.position)
		if not meets:
			continue
		seen += 1
		if e.get_meta("set_name", "") == name:
			return e
		if seen >= 3:
			break
	return null

func _room_at(p: Vector2) -> int:
	return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)

# The stage-end rule (CONFIRMED 2026-11-15, stages/00_10.md step 7): the stage timer 0x825950b0 wakes the boss chest (0x215) and sets the finished flag 0x80 only when the stage
# record boss (+0x28c = the first spawned object with the boss byte +0xec = focus_enemy) has +0x1d3 (finished / removed). Other boss-flagged objects (00_10: DLL_FcDraPet) do not count.
# Stages whose boss class has no boss byte (focus_enemy null) keep the old rule: every placed boss done.
func _stage_boss_done() -> bool:
	if use_host_completion:
		return boss_flag
	if bosses.is_empty():
		return false
	var ok := func(b) -> bool: return not is_instance_valid(b) or b.removed or b.get("finished") == true
	if focus_enemy != null:   # a freed stage boss (is_instance_valid false) counts as finished
		return ok.call(focus_enemy)
	return bosses.all(ok)

# Gimmick stage-start gate (docs/gimmicks/gearobj.md Pass 2): the exe's vt+0x50 "stage not started" is true from creation until the stage flow
# state 10. A gimmick opts in by handing its `stage_start` callable here; it is called once when the stage starts (at once if it already has).
func on_stage_start(call: Callable) -> void:
	if stage_started:
		call.callv([])
	else:
		_start_calls.append(call)

# Stage start (0x8247c3b0): once per stage; solo without an intro camera and online clients follow Hud.timer_started.
func _check_stage_start() -> void:
	if stage_started or session == null or session.hud == null or not session.hud.timer_started:
		return
	begin_stage()

func begin_stage() -> void:
	if stage_started:
		return
	stage_started = true
	var calls := _start_calls
	_start_calls = []
	for c in calls:
		if c.is_valid():
			c.callv([])

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	_check_stage_start()
	_retarget()
	for m in movers:
		m.update(dt, players)
	if hit != null:
		hit.invalidate_movers()
	for sw in foot_switches:
		sw.step(dt, players)
	if not boss_flag and not bosses.is_empty() and _stage_boss_done():
		boss_flag = true   # the stage's boss-finished flag 0x80 (the stage timer sets it and sends 0x215, STAGES.md): every boss door opens and stays open
		boss_completed.emit()
	for d in boss_doors:
		d.forced_open = boss_flag
		d.step(dt)
	if boss_chest != null and boss_chest.dormant:
		if boss_skipped:
			_wake_boss_chest()
		elif _stage_boss_done():   # Gergoth's death has finished (anim 0x19 over) / Brauner +0x1d3 at OnDeath: the chest appears
			boss_chest.appear()
	if boss_skipped and not arena_floors_broken and not fafni_floors.is_empty():
		_break_arena_floors()
	for zone in zones:
		if zone.driver != null:
			continue
		var limit := int(zone.z.spawnLimit)
		for e in zone.members:
			# Some pooled classes start the timer at kill, even before removal.
			# Their guest death presentation must never start a second spawn.
			if e.puppet:
				continue
			if not (e.removed or (e.get("zone_wait_from_kill") == true and e.get("killed") == true)):
				continue
			if not zone.waits.has(e):
				zone.waits[e] = randf_range(3.0, 5.0)
				zone.spots[e] = _zone_respawn_spot(zone.z)   # the new spot is picked at once, the reset comes after the wait
			zone.waits[e] -= dt
			if zone.waits[e] > 0.0:
				continue
			if limit != 0 and zone.spawned >= limit:
				continue   # limit reached: stays gone
			zone.waits.erase(e)
			var spot: Vector2 = zone.spots.get(e, Vector2.INF)
			zone.spots.erase(e)
			zone.spawned += 1
			_place_in_zone(e, zone.z, spot)
			e.spawn_pos = e.position
			if "fade" in e:
				e.fade = 0.0
			e.reset()

# Asset folder ids come from the OPD file name (p_mino_HD.opd -> mino_hd); set.dat/zones use the EnemyParam name (minoHD):
# map through index.json stats.name (tools/enemies2godot.mjs), else the name itself.
static var _dir_by_name := {}
# EnemyParam row of a class as enemy.json "stats" (classes in SPRITE_OF have no asset folder of their own).
static func _param_stats(n: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://assets/json/EnemyParam_named.json"))
	if d is Dictionary:
		for r in d.get("records", []):
			if r.get("name", "") == n:
				return {"name": n, "display_name": r.get("display_name"), "hp": int(r.get("o06", 0)), "record": r}
	return {}

const ENEMY_DIR_DLC := "res://assets/enemies_dlc/"
const DLC_SPRITES := {"DLL_Ryukotsu": "03/dll_ryukotsu/ryukotsu", "DLL_FuDokugan": "03/dll_dokugan/dokugan", "DLL_FuKyokotsu": "03/dll_kyokotsu/kyokotsu", "DLL_FuRyukibi": "03/dll_ryukibi/ryukibi", "DLL_PSfishh": "04/dll_psfishh/fmhb", "DLL_PSukobach": "04/dll_psukobach/ukback", "DLL_PSgaibon": "01/dll_psgaibon/gyaibo", "DLL_FcDraPet": "02/dll_fccommon/fccommon", "DLL_FcGuillotine": "02/dll_fcgilo/fcgilo", "DLL_FCaltair": "02/dll_fcnomi/fcnomi", "DLL_PSberrigan": "01/dll_psberrigan/beriga", "DLL_PSanfauglir": "01/dll_psanfauglir/fenrai", "DLL_FuFugubara": "03/dll_fuguba/fuguba", "DLL_FCbigbat": "02/dll_fcbigbat/fcbigbat", "DLL_FuKetsugan": "03/dll_ketsugan/ketsugan", "DLL_FuSimon": "03/dll_sklsimon/sklsimon", "DLL_FuHisyouka": "03/dll_hisyouka/hisyouka", "DLL_FuHiguruma": "03/dll_higuru/higuru", "DLL_FuHbsr": "03/dll_hibashira/hibashira", "DLL_FuHannya": "03/dll_hannya/hannya", "DLL_FCzombi": "02/dll_fczombi/fczombi", "DLL_PSkillerf": "04/dll_pskillerf/uo", "DLL_FCbat": "02/dll_fcbat/fcbat", "DLL_FCcrow": "02/dll_fccrow/fccrow", "DLL_FCredskl": "02/dll_fcskl/fcskl", "DLL_FCskl": "02/dll_fcskl/fcskl", "DLL_FCbonep": "02/dll_fcbonep/fcbonep", "DLL_FCnomi": "02/dll_fcnomi/fcnomi", "DLL_FCpanther": "02/dll_fcpanther/fcpanther", "DLL_FCaxe": "02/dll_fcarmor/fcarmor", "DLL_FClance": "02/dll_fcarmor/fcarmor", "DLL_FCmummy": "02/dll_fcmummy/fcmummy","DLL_FCwhitedra": "02/dll_fcwhitedra/fcwhitedra", "DLL_FCdeath": "02/dll_fcdeath/fcdeath", "DLL_FCfranc": "02/dll_fcfranc/fcfranc", "DLL_Region": "04/dll_region/region", "DLL_PsBeel": "01/dll_psbeel/bel", "DLL_FcDracula": "02/dll_fcdracula/fcdracula", "DLL_FCmedusa": "02/dll_fcmedusa/fcmedusa", "DLL_FCghost": "02/dll_fcghost/fcghost", "DLL_FCmeduhead": "02/dll_fcmeduhead/fcmeduhead", "DLL_FCfishman": "02/dll_fcfishman/fcfishman"}   # Extra Stage "Origins" enemy classes (DLL_*, docs/DLC_ENEMIES.md): baked set per class; no EnemyParam row (stats unknown)

static var _dlc_rows := {}

static func _dlc_stats(n: String):   # {name, record} of the first DLC EnemyParam row with this class name, or null
	if _dlc_rows.is_empty():
		_dlc_rows["_"] = null
		var d := DirAccess.open("res://assets/json")
		if d != null:
			for f in d.get_files():
				if f.begins_with("EnemyParam_dlc") and f.ends_with(".json"):
					var j = JSON.parse_string(FileAccess.get_file_as_string("res://assets/json/" + f))
					if j is Dictionary:
						for r in j.get("records", []):
							if not _dlc_rows.has(r.name):
								_dlc_rows[r.name] = {"name": r.name, "record": r}
	return _dlc_rows.get(n, null)

# Exact-case asset folder of an enemy name ("" when none): Windows' case-insensitive file system accepts `YA_SK7` for the folder `ya_sk7`, an exported build does not
# (Godot "case mismatch ... will not open when exported", stages/00_03.md fix 2), so the folder list decides, matched case-insensitively.
static var _enemy_dirs := {}
static func _exact_enemy_dir(n: String) -> String:
	if _enemy_dirs.is_empty():
		_enemy_dirs["_"] = ""
		var d := DirAccess.open(ENEMY_DIR)
		if d != null:
			for f in d.get_directories():
				_enemy_dirs[f.to_lower()] = f
	return _enemy_dirs.get(n.to_lower(), "")

static func _enemy_dir(n: String) -> String:
	if DLC_SPRITES.has(n):
		return ENEMY_DIR_DLC + DLC_SPRITES[n]
	var exact := _exact_enemy_dir(n)
	if exact != "":
		return ENEMY_DIR + exact
	if _dir_by_name.is_empty():
		_dir_by_name["_"] = ""
		var idx = JSON.parse_string(FileAccess.get_file_as_string(ENEMY_DIR + "index.json")) if FileAccess.file_exists(ENEMY_DIR + "index.json") else null
		if idx is Dictionary:
			for a in idx.get("assets", []):
				if a.get("stats") is Dictionary and not _dir_by_name.has(a.stats.name):
					_dir_by_name[a.stats.name] = a.id
	return ENEMY_DIR + str(_dir_by_name.get(n, n))

# enemy.json of an asset folder, or null (warning, counted in `skipped`) when missing.
func _enemy_json(dir: String, n: String):
	if DLC_SPRITES.has(n):   # no enemy.json: the stats row comes from the DLC package's EnemyParamNN.dat (tools/dlc_enemyparam.mjs -> json/EnemyParam_dlcNN.json)
		return {"stats": _dlc_stats(n)}
	var f := dir + "/enemy.json"
	var json = JSON.parse_string(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else null
	if json is Dictionary and json.get("stats") == null and _dlc_stats(n) != null:   # base-game class whose EnemyParam row sits in a DLC package (mum: EnemyParam01.dat)
		json["stats"] = _dlc_stats(n)
	if not json is Dictionary:
		push_warning("StageObjects: no enemy data for '%s' (%s), skipped" % [n, f])
		skipped[n] = skipped.get(n, 0) + 1
		return null
	return json

# Every frame each enemy re-picks its target (nearest player, ties -> lowest slot; ENEMY_AI.md). Parent runs before the enemies' own update.
func _retarget() -> void:
	# = session.nearest_player(e.position) per enemy, with the players' target points read once per frame (M6/01: ~116 enemies x a method call each)
	if session == null:   # bare StageObjects (tests): no players to aim at
		return
	var ps: Array = []
	var tps: Array = []
	for slot in session.players.size():
		var p: Variant = session.players[slot]
		if is_instance_valid(p) and session.is_present(slot):
			ps.append(p)
			tps.append(p.target_point() if p.has_method("target_point") else p.position)
	for e in all_enemies():
		if is_instance_valid(e):
			if e.has_method("accepts_target") and is_instance_valid(e.target) and ps.has(e.target) and not e.accepts_target():
				continue   # the class's vt+0x48 refuses the new pick
			var best: Node2D = null
			var bd := INF
			var pos: Vector2 = e.position
			for i in ps.size():
				var d: float = pos.distance_squared_to(tps[i])
				if d < bd:   # strict: ties keep the lowest slot
					bd = d
					best = ps[i]
			e.target = best

## The splash follows the live surface. An empty array means tile water only.
func water_volumes() -> Array:
	for w: Variant in waters:
		if w is GimmickSluiceWater:
			return [_water_volume(GimmickSluiceWater.POOL_A, w.level), _water_volume(GimmickSluiceWater.POOL_B, w.fill)]
	return []

func _water_volume(pool: Rect2, amount: float) -> Variant:
	if amount <= 0.0:
		return null
	var top: float = GimmickSluiceWater.surface(pool, amount)
	return Rect2(pool.position.x, top, pool.size.x, pool.end.y - top)
