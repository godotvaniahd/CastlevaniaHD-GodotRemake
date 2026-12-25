# godot/: project layout

Godot 4.7 project of CastlevaniaHD-GodotRemake. Open this folder (`project.godot`) in the editor. The main scene is `res://main/game_view.tscn`: it draws the game with at least 1080 lines and scales the picture to the window; inside it runs `res://main/flow.tscn` (title, menus, lobby, stage).

Code conventions: one folder per thing (`enemies/<name>/`, `characters/<name>/`), `class_name` scripts, tests mirror the source folders. After adding a `class_name`, run the editor import once (`--import`).

## Top level
| Path | What it holds |
|---|---|
| `main/` | `game_view.tscn` / `game_view.gd` (the picture in the window), `flow.tscn` / `scene_flow.gd` (screen flow: logo, title, menus, lobby, stage) and `main.tscn` / `main.gd` (the stage scene; `-- --stage 00_01` or `-- --selftest` boot straight into it) |
| `characters/` | Playable characters, see below |
| `enemies/` | Enemies, see below |
| `stage/` | Stage runtime shared by all stages: `stage_session` (one play session), `stage_objects` (spawns set.dat content), `stage_hit` / `body_probe` / `stage_mover` (collision and movement helpers), `player_camera`, `stage_balance`, `suction_points` |
| `gimmicks/` | One script per stage object type (`gimmick_<name>.gd`: bell, chest, elevator, fountain, break wall, ...) plus `action_prompt` |
| `combat/` | Shared combat and effect code: `damage`, `hit_check`, `hit_spark`, `damage_number`, and the effect building blocks (`fx_burst`, `fx_blob`, `fx_pieces`, `fx_sprite`, `debris`, `dust`, `blood_effect`, `afterimage_trail`) |
| `items/` | Item data and use: `item_catalog` / `item_def` (rows of the item tables), `equip_stats`, `grimoire_stats`, `pickup`, `soul_drop`, `use_item` |
| `ui/` | `hud/`, `menus/` (pause, grimoire, shop, compendiums, stage menu), `screens/` (title, main menu, solo lobby, results, loading, logo), `widgets/` (menu frame, list, popup, bone scroll) |
| `audio/` | `bgm_player`, `se_player`, `stage_bgm` (music cue per stage) |
| `input/` | `input_map` (action setup), `menu_input` |
| `save/` | `save_data` |
| `formats/` | Loaders for the game's own formats: `opd_loader` (sprites / animations), `jnt_player` (joint-animated enemies), `sprite_flip`, `draw_order`, the palette shaders (`palette_sprite*.gdshader`: sprites are palette-index images coloured by a shader, never baked to RGB) |
| `debug/` | Debug tools (F3 overlay, F4 inventory, teleport, time) and the enemy / joint viewers (`enemy_viewer.tscn`, `jnt_viewer.tscn`). Always on for now; to be hidden before a public build (roadmap M6) |
| `tests/` | Headless tests and render scripts, see below |
| `assets/` | **Generated, git-ignored.** See below |
| `bin/`, `build_info.txt`, `.godot/` | Local build output and editor cache. Git-ignored |
| `export_presets.cfg` | Export presets |

## characters/
- `common/`: the shared base. `player.gd` (the player body), `character_attack.gd` (X / Y weapons), `character_spells.gd` (B spells / souls), `character_skill.gd` (RB), `character_def.gd`, `character_kit.gd` + `character_registry.gd` (one registry of characters), `player_damage.gd`, `target_rehit.gd`, `weapons/` (shared weapon swing / thrown / cast objects).
- One folder per character: `soma`, `alucard`, `jonathan`, `charlotte`, `shanoa` (base cast), `belmont` (shared Belmont whip and subweapons), `richter`, `simon`, `julius`, `maria`, `yoko`, `fuma` (DLC). Each holds its `<name>_kit.gd`, attack / spells scripts, its spell objects, and a `.tres` definition. Soma also has `souls/` (bullet / enchant / guardian souls) and `weapons/`.

## enemies/
- `common/`: `enemy_base.gd` (the base class: state, boxes, hit / death, drops) and `shot_sprite.gd`. Things used by several enemies live here.
- One folder per enemy, `enemies/<name>/enemy_<name>.gd`, plus the shots and effects only that enemy uses (for example `dullahan/` has the Ghost Chaser and the ground blade).

## assets/ (generated)
Created by `node tools/rebuild_assets.mjs` from the game files in `../game/`; never committed (see `CONTRIBUTING.md` at the repo root).
- `json/`: decoded data tables (`EnemyParam_named.json`, spell / glyph / item sets, DLC tables, stage data).
- `enemies/`, `enemies_dlc/`: baked enemy sprites (`<asset>/` with indexed frames, palette, `enemy.json`) and `index.json`.
- `players/`, `soma/`: character sprites and `animmap.json` (DLL anim id -> OPD anim).
- `stage00` ... `stage00_11` (+ `gimmicks`, `gimmicks_arc`): per-stage maps, collision, set.dat content, backgrounds. Chapter 1 = `stage00`; the others follow the game's stage numbers.
- `fx/`: effect and weapon sprites (`common`, `glyph`, `skill`, `surface`, `weapon`).
- `items/`, `ui/`, `audio/` (music and sound files), `stage_bgm.json`, `stage_chapters_dlc.json`.

## tests/
`tests/<area>/` mirrors the source folders (`audio`, `characters`, `combat`, `debug`, `enemies`, `formats`, `gimmicks`, `items`, `save`, `stage`, `ui`). `tests/tools/` holds non-test scripts: the `*_render.gd` render scripts used to look at sprites and effects, and scanners.

Run one test (the Godot console exe is in `../tools_ext/godot/`):
```
Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/<area>/<name>.gd
```

## Multiplayer test level

Debug level (`godot/stage/test_level.gd`, not an original stage): plain rectangle room with a respawning zombie zone (real zone respawn, 3..5 s), a gold chest (500 gold), an item chest (item 7321) and a boss chest that ends the level (Success, Results). Two players in one coop session; there is no per-player input yet, so player 2 stands still.

```bash
tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --path godot -- --stage test_mp
```

Test: `res://tests/stage/test_level_test.gd`.

Online prototype (two computers on one LAN, add `--char <id>` to pick the character: 1 Soma, 2 Alucard, 3 Jonathan, 4 Julius, 5 Richter, 6 Shanoa, 7 Charlotte, 8 Yoko, 9 Maria, 10 Simon, 11 Fuma): the host starts with `--host`, the other with `--join <host IP>`; the level loads when both are connected. Test: `res://tests/net/net_session_test.gd`.

```bash
tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --path godot -- --stage test_mp --host
```

```bash
tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --path godot -- --stage test_mp --join 192.168.1.10
```

## Level list (lobby "Select a Chapter")

The lobby's levels are `LevelDef` resources (`stage/level_def.gd`) in `godot/stage/levels/*.tres`, loaded and sorted by number by `LevelRegistry` (`stage/level_registry.gd`). Fields: number, title, stage id, unlock rule (chain / always), records (High Score / Best Time), Hard list, provenance note. Chapters 1-11 are the original list; level 999 is the multiplayer test level (always listed, last, no records). To add a level, add a `.tres` there (and a stage id the stage loader can run). Test: `tests/stage/level_registry_test.gd`.
