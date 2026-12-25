# Contributing

## 1. What you need
- **Your own copy of the game** (XBLA): the package zip, and optionally the December 2011 title update and the DLC packages. Never commit or share them.
- **Godot 4.7.2** (standard build, not .NET): https://godotengine.org/download
- **Node.js 18 or newer** (22 recommended): runs the asset tool. No npm packages are needed.
- For sound: **ffmpeg** with libvorbis and **vgmstream-cli** on your PATH (or `VGMSTREAM=<path to vgmstream-cli>`).

## 2. Put the game files in place
Step-by-step guide (where the files are on your console, exact file names and checksums, troubleshooting): [ASSETS.md](ASSETS.md).

Copy the game package, the title update (optional, recommended: the project targets the patched game) and any DLC into `game/` as they come off the console, file names unchanged, any folder layout (zips with one package each work too). `node tools/rebuild_assets.mjs --list` shows what was found.

## 3. Build the assets
```
node tools/rebuild_assets.mjs
```
This extracts your game files into `_scratch/rebuild/` and writes `godot/assets/` (both git-ignored). It takes a while the first time; later runs skip finished steps (`--force` redoes them).
Check the result against the reference checksums: `node tools/rebuild_assets.mjs --verify` (audio may differ slightly with other ffmpeg versions; that is only a warning).

Online play on desktop also needs the WebRTC plugin: `node tools/fetch_webrtc.mjs` (downloads the official godotengine/webrtc-native release into `godot/addons/webrtc_native/`).

## 4. Open and run
Open `godot/project.godot` in Godot 4.7.2 and press F5. The first open imports all assets (slow once). If you imported them before 2026-12-25, run `node tools/fix_imports.mjs` once and open the project again (faint edges of smoke and fire had wrong colours).

## 5. Tests
Tests are headless scripts under `godot/tests/<area>/`. Run the ones for what you changed:
```
godot --headless --path godot --script res://tests/<area>/<name>.gd
```
A test prints `FAIL ...` lines and exits non-zero on failure. Some tests expect the original author's Windows tool layout (`tools_ext/`) or the online server and skip or fail without them; `godot/tests/tools/` holds render / probe scripts, not tests.

## 6. How the code is written
- **Faithful, not guessed.** Behaviour comes from the original game (its code, data, or careful observation), not from other Castlevania games or memory. Comments like `# 0x822be200` point at the original routine a piece of code was taken from; keep them.
- **No game assets in git**: no extracted art, sound, text dumps, or game files. Only code.
- Comments that cite `docs/...` (for example `docs/AUDIO.md "..."`) point at the research notes, published separately in [CastlevaniaHD-Research](https://github.com/godotvaniahd/CastlevaniaHD-Research) (the same file names at its root, e.g. `AUDIO.md`; a few internal notes are not published). Leave them in place; they keep the code traceable.
- Keep the existing style: state machines that mirror the original (`match state` / `match sub`), named constants, short comments.
- One change per pull request, with the tests of the touched area passing. Describe what you changed and how you checked it (test, or what you saw in play).
