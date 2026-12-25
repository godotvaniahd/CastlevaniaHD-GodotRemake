// Rebuild every generated asset from the original XBLA zip, or verify them against tools/assets.sha256.
// Node >=18, no deps (audio step also needs ffmpeg+libvorbis and vgmstream-cli, see docs/AUDIO.md).
// Usage:
//   node tools/rebuild_assets.mjs [--zip <file.zip>] [--tu <TU file>|--no-tu] [--work <dir>] [--no-audio] [--force]   rebuild (skips steps whose output exists unless --force)
//   node tools/rebuild_assets.mjs --verify [--no-audio]       check generated files against tools/assets.sha256
//   node tools/rebuild_assets.mjs --list                      show which game files were found below game/
// --game <dir> (default game/): where the game files are: raw console packages (any folder layout) or one zip per package.
//   node tools/rebuild_assets.mjs --update-manifest [--no-audio]   rewrite tools/assets.sha256 from the files on disk (--no-audio keeps old audio entries)
// --work (default _scratch/rebuild, git-ignored) holds the unzipped package and the extracted game files.
// --tu: Dec 2011 title update (STFS LIVE, default: the TU_* file below game/). Its data files are overlaid on the base
// extraction and the .xexp/.dllp delta patches are applied (tools/xexpatch.mjs); the target is the patched game.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { cueGainDb } from './audio_gain.mjs';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const flag = (n) => args.includes(n);
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
// Original game files live in game/ (git-ignored, ASSETS.md), anywhere below it: the raw STFS packages as copied off
// the console (fixed content file names, PACKAGES below; title update TU_*), or No-Intro style zips holding one package each.
const GAME = path.resolve(ROOT, opt('--game', 'game'));
const WORK = path.resolve(ROOT, opt('--work', '_scratch/rebuild'));
const MANIFEST = path.join(ROOT, 'tools', 'assets.sha256');
const NO_AUDIO = flag('--no-audio');
const FORCE = flag('--force');
// Content file name -> [package name (= its No-Intro zip name; DLC are numbered in this name's sort order), SHA-256 of the raw file]
const PACKAGES = {
  '652844FE3155A56E8CE9CA6EF3D78208784BB55558': ['Castlevania - Harmony of Despair (World) (XBLA)', 'b88c0a2481685dad0fbc9e4ef3589cd1a601bb10952389edb723e1eb78b6d49e'],
  '36DA9EF296B35F21C2470D71D9A21F5F8DFC6DDE58': ['Castlevania - Harmony of Despair - Beauty, Desire, Situation Dire Map Pack (World) (Addon)', '8c1217d41afbad81e6e946a8a5e4ada7a2cbeaf13a0a88cb68859e00786c6609'],
  '8DB70085912C5829AC27A086CB48D8B39E2744FA58': ['Castlevania - Harmony of Despair - Extra Stage - Lord of Flies (World) (Addon)', '2a554efc8c7e0c7d06f98a4630df4defae25f748de588fb765af71015d3f93c8'],
  'B7ED140B15B0633AF9A9CDC03BA3FCDCAE40188D58': ['Castlevania - Harmony of Despair - Extra Stage - Origins (World) (Addon)', '5b630862868b6123514362177efab52d97ef0fe0c6af4ac4efb1f78adc478130'],
  'E939382FFF0128B6E9FBA68C8F1BDB186EA8ABA758': ['Castlevania - Harmony of Despair - Extra Stage - The Legend of Fuma (World) (Addon)', '65603f296008cc0531fcc5af5b856075b2d1697f7f0ff48145b9b1df256c8855'],
  '9CF520072EB8FA1F1BFFAE7F2C4CC375043CDA9658': ['Castlevania - Harmony of Despair - Extra Stage - The One Who is Many (World) (Addon)', '4e7f4fa7ac24381bf6de96f65b43a5e82eb2539998966641987bbe5a8a54006e'],
  '4409D8560E8F59DEDB448006A29C59A848CD5EE358': ['Castlevania - Harmony of Despair - Getsu Fuma Character Pack (World) (Addon)', 'e5bcb5fa8615985289e4c5ef37bc49d45ed6a99829d0a7f090958bf65a874546'],
  '6B3288174B104C3F6DAB3745EFD926FAE1633C9158': ['Castlevania - Harmony of Despair - Julius Belmont Character Pack (World) (Addon)', 'fee8b22bfaa015746db5f40c0bbeb8f94f596db22088478e07ff99e15147c722'],
  '7BCC4D1584357909C3590FD2CF556CB5C461841758': ['Castlevania - Harmony of Despair - Maria Rendard Character Pack (World) (Addon)', 'f644b742e82e0374b740ea61114a1bc1b70ff351a0449ba104042ebe6d2df78a'],
  'F8DC444EBF6B95EF7B512EBEF08166CF19BE00C058': ['Castlevania - Harmony of Despair - Music Pack 1 (World) (Addon)', '6a8d2f6cf213cc09b1631f885e253708840ef66bc8f5ad74e8946a238d3da963'],
  'EFF0D697C13160626B286CDB8845F984F0E3A8C558': ['Castlevania - Harmony of Despair - Music Pack 2 (World) (Addon)', 'ffdf11c9597d6a139630f10abcdad485cd92e9cff642e8b78d48a9badba30151'],
  '790C6B622EF79C9F915DE7B07A9689061C04592858': ['Castlevania - Harmony of Despair - Richter Belmont Character Pack (World) (Addon)', '41be59f495d87baaf3c363889300ab357302adb8a754af744d628e09ea515293'],
  '2DFBA40020122B64483033DAAF9ABDCA3D88E1CB58': ['Castlevania - Harmony of Despair - Simon Belmont Character Pack (World) (Addon)', '36c4985d7112c4fc4e89f35503e2d624392dfeb71445bb50a5bbf8b88ae68aa3'],
  '8DCC2DA228A8A90B6779B50577552677467E899A58': ['Castlevania - Harmony of Despair - Yoko Belnades Character Pack (World) (Addon)', 'e370b03b12617dc3c9f20899499eb53b9016044ab720c35eaa0a7fed49e57429'],
};
const BASE_NAME = PACKAGES['652844FE3155A56E8CE9CA6EF3D78208784BB55558'][0];
// Every package found below game/: { name, file, zip, sha256 (raw packages only) }. A raw file wins over a zip of the same package.
const FOUND = (() => {
  const m = new Map(); let tu = null, tuZip = null;
  const files = []; (function w(d) { if (fs.existsSync(d)) for (const e of fs.readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) { const p = path.join(d, e.name); if (e.isDirectory()) w(p); else files.push(p); } })(GAME);
  for (const f of files) {
    const b = path.basename(f);
    if (/^TU_/i.test(b)) { tu ??= f; continue; }
    const k = PACKAGES[b.toUpperCase()];
    if (k) { m.set(k[0], { name: k[0], file: f, zip: false, sha256: k[1] }); continue; }
    if (!/\.zip$/i.test(b)) continue;
    const name = b.replace(/\.zip$/i, '');
    if (/ - TU \d/i.test(name)) { tuZip ??= f; continue; }
    if (!m.has(name)) m.set(name, { name, file: f, zip: true });
  }
  return { pkgs: m, tu: tu || tuZip };
})();
const basePkg = opt('--zip') ? { name: BASE_NAME, file: path.resolve(opt('--zip')), zip: /\.zip$/i.test(opt('--zip')) }
  : FOUND.pkgs.get(BASE_NAME) || [...FOUND.pkgs.values()].find((p) => p.zip && /\(XBLA\)/i.test(p.name)) || null;
const ZIP = basePkg ? basePkg.file : null;
// DLC packages in name order (the package numbers dlcpk/NN depend on it); Music Packs are not used.
const DLC = [...FOUND.pkgs.values()].filter((p) => p !== basePkg && p.name !== BASE_NAME && !/\(XBLA\)/i.test(p.name) && !/Music Pack/i.test(p.name)).sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
const TU = flag('--no-tu') ? null : opt('--tu') ? path.resolve(opt('--tu')) : FOUND.tu;
const TU_ZIP = !!TU && /\.zip$/i.test(TU);
// Generated trees covered by the manifest. Audio is encoder-dependent (ffmpeg/libvorbis version), so a mismatch there is only a warning.
const TREES = ['assets/json', 'assets/audio', 'godot/assets'];
const SOFT = (rel) => rel.startsWith('assets/audio/') || rel.startsWith('godot/assets/audio/');

const P = (...a) => path.join(ROOT, ...a);
const log = (...a) => console.log('[rebuild]', ...a);

function walk(dir, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out); else out.push(p);
  }
  return out;
}
function sha(file) {
  const h = crypto.createHash('sha256'); const fd = fs.openSync(file, 'r'); const buf = Buffer.alloc(1 << 20);
  for (let n; (n = fs.readSync(fd, buf, 0, buf.length, null)) > 0;) h.update(buf.subarray(0, n));
  fs.closeSync(fd); return h.digest('hex');
}
const rel = (f) => path.relative(ROOT, f).split(path.sep).join('/');

function node(script, ...a) {
  const r = spawnSync(process.execPath, [P('tools', script), ...a], { stdio: 'inherit', cwd: ROOT });
  if (r.status !== 0) throw new Error(`${script} ${a.join(' ')} failed (${r.status})`);
}

// ---- manifest ----
function collect() {
  const m = new Map();
  // Godot *.import files are editor bookkeeping (random uids, import history): never part of the manifest.
  for (const t of TREES) for (const f of walk(P(t))) if (!/\.import/i.test(path.basename(f))) m.set(rel(f), sha(f));
  return m;
}
function updateManifest() {
  const m = collect();
  // keep old entries for files this run cannot produce: audio under --no-audio
  if (fs.existsSync(MANIFEST)) for (const [k, h] of readManifest().e) if (!m.has(k) && NO_AUDIO && SOFT(k)) m.set(k, h);
  const lines = ['# sha256  path   (generated by tools/rebuild_assets.mjs --update-manifest)'];
  const old = fs.existsSync(MANIFEST) ? fs.readFileSync(MANIFEST, 'utf8').split(/\r?\n/) : [];
  if (basePkg?.zip && fs.existsSync(ZIP)) lines.push(`# source-zip ${sha(ZIP)} ${path.basename(ZIP)}`);
  else lines.push(...old.filter((l) => l.startsWith('# source-zip ')));   // raw package: keep the zip line (the raw hash is in PACKAGES)
  if (TU && !TU_ZIP && fs.existsSync(TU)) lines.push(`# title-update ${sha(TU)} ${path.basename(TU)}`);
  for (const k of [...m.keys()].sort()) lines.push(`${m.get(k)}  ${k}`);
  fs.writeFileSync(MANIFEST, lines.join('\n') + '\n');
  log(`manifest: ${m.size} files -> tools/assets.sha256`);
}
function readManifest() {
  const e = new Map(); let zip = null, tu = null;
  for (const l of fs.readFileSync(MANIFEST, 'utf8').split(/\r?\n/)) {
    const z = l.match(/^# source-zip (\w+) /); if (z) zip = z[1];
    const t = l.match(/^# title-update (\w+)/); if (t) tu = t[1];
    const m = l.match(/^([0-9a-f]{64})  (.+)$/); if (m && !m[2].endsWith('.import')) e.set(m[2], m[1]);
  }
  return { e, zip, tu };
}
function verify() {
  if (!fs.existsSync(MANIFEST)) throw new Error('tools/assets.sha256 missing');
  const { e, zip, tu } = readManifest(); const have = collect();
  let bad = 0, soft = 0;
  const miss = (k, why) => { if (SOFT(k) && NO_AUDIO) return; if (SOFT(k)) { soft++; } else { bad++; } console.log(`${SOFT(k) ? 'WARN' : 'FAIL'} ${why}: ${k}`); };
  let imp = 0; // *.import files only exist after the project was opened in Godot
  for (const [k, h] of e) { if (!have.has(k)) { if (k.endsWith('.import')) imp++; else if (!(SOFT(k) && NO_AUDIO)) miss(k, 'missing'); } else if (have.get(k) !== h) miss(k, 'hash differs'); }
  for (const k of have.keys()) if (!e.has(k)) miss(k, 'not in manifest');
  if (basePkg && !basePkg.zip && basePkg.sha256 && fs.existsSync(ZIP)) { if (sha(ZIP) !== basePkg.sha256) { bad++; console.log('FAIL game package hash differs'); } else log('game package OK'); }
  else if (zip && ZIP && fs.existsSync(ZIP)) { if (sha(ZIP) !== zip) { bad++; console.log('FAIL source zip hash differs'); } else log('source zip OK'); }
  if (tu && TU && !TU_ZIP && fs.existsSync(TU)) { if (sha(TU) !== tu) { bad++; console.log('FAIL title update hash differs'); } else log('title update OK'); }
  if (imp) log(`${imp} Godot *.import files missing (open godot/ in the editor once)`);
  log(`verify: ${e.size} manifest entries, ${bad} failures, ${soft} audio warnings (encoder-dependent)`);
  process.exit(bad ? 1 : 0);
}

// ---- unzip (single-entry zip, deflate or stored, no deps) ----
function unzip(zipPath, outDir) {
  const fd = fs.openSync(zipPath, 'r'); const size = fs.fstatSync(fd).size;
  const tail = Buffer.alloc(Math.min(size, 70000)); fs.readSync(fd, tail, 0, tail.length, size - tail.length);
  const eocd = tail.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]));
  let cdOff = tail.readUInt32LE(eocd + 16); const n = tail.readUInt16LE(eocd + 10);
  const cd = Buffer.alloc(size - cdOff); fs.readSync(fd, cd, 0, cd.length, cdOff);
  let p = 0;
  for (let i = 0; i < n; i++) {
    const method = cd.readUInt16LE(p + 10); let csize = cd.readUInt32LE(p + 20); const nl = cd.readUInt16LE(p + 28), xl = cd.readUInt16LE(p + 30), cl = cd.readUInt16LE(p + 32);
    const lho = cd.readUInt32LE(p + 42); const name = cd.toString('utf8', p + 46, p + 46 + nl); p += 46 + nl + xl + cl;
    if (name.endsWith('/')) continue;
    const lh = Buffer.alloc(30); fs.readSync(fd, lh, 0, 30, lho);
    const start = lho + 30 + lh.readUInt16LE(26) + lh.readUInt16LE(28);
    const out = path.join(outDir, ...name.split('/')); fs.mkdirSync(path.dirname(out), { recursive: true });
    const src = fs.createReadStream(zipPath, { start, end: start + csize - 1 });
    return { name, out, method, src };
  }
}
// Raw STFS file of a package: the file itself, or its one entry unzipped into tmp.
async function rawPackage(file, tmp) {
  if (!/\.zip$/i.test(file)) return file;
  fs.rmSync(tmp, { recursive: true, force: true });
  const z = unzip(file, tmp);
  await new Promise((res, rej) => {
    const dst = fs.createWriteStream(z.out); const s = z.method === 8 ? z.src.pipe(zlib.createInflateRaw()) : z.src;
    s.on('error', rej); dst.on('finish', res); dst.on('error', rej); s.pipe(dst);
  });
  return z.out;
}

// ---- title update: overlay full files, patch default.xex + player DLLs in place (originals kept as *.base) ----
async function applyTitleUpdate(ex, mark) {
  if (!fs.existsSync(TU)) throw new Error(`title update not found: ${TU}`);
  const tuFile = await rawPackage(TU, path.join(WORK, 'tupkg'));
  const id = sha(tuFile);
  if (fs.existsSync(mark) && fs.readFileSync(mark, 'utf8').trim() === id) { log('1b  title update already applied, skipping'); return; }
  if (fs.existsSync(mark)) throw new Error('a different title update was applied; rerun with --force');
  log(`1b  title update ${path.basename(TU)}`);
  const tu = path.join(WORK, 'tu'); fs.rmSync(tu, { recursive: true, force: true });
  node('stfs_extract.mjs', tuFile, tu);
  if (TU_ZIP) fs.rmSync(path.join(WORK, 'tupkg'), { recursive: true, force: true });
  let n = 0;
  for (const f of walk(tu)) {
    const r = path.relative(tu, f); const dst = path.join(ex, r);
    if (/\.(xexp|dllp)$/.test(f)) {
      const bin = dst.replace(/\.xexp$/, '.xex').replace(/\.dllp$/, '.dll'); const orig = bin + '.base';
      if (!fs.existsSync(orig)) fs.renameSync(bin, orig);
      node('xexpatch.mjs', orig, f, bin);
    } else { fs.mkdirSync(path.dirname(dst), { recursive: true }); fs.copyFileSync(f, dst); n++; }
  }
  fs.rmSync(tu, { recursive: true, force: true });
  fs.writeFileSync(mark, id + '\n');
  log(`1b  overlaid ${n} files`);
}

// One stage -> godot/assets/stage<MM>: atlases, hit.bin, far/map pictures, start points, placement json (needs assets/json/stage/stage<id>_set.json from setdat.mjs).
function stageToGodot(id, data) {
  const tmp = path.join(WORK, 'arc');
  const s0 = P('godot/assets/' + (id === '00_00' ? 'stage00' : 'stage' + id)); fs.mkdirSync(s0, { recursive: true });
  for (const k of ['bg', 'fg']) {
    node('unarc.mjs', path.join(data, `arc/stage${id}_${k}.arc`), tmp);
    const dds = path.join(tmp, `data/stage/stage${id}_${k}.dds`);
    node('dds2png.mjs', dds, path.join(s0, `stage${id}_${k}.png`));
    node('dds2png.mjs', dds, path.join(s0, `stage${id}_${k}_m1.png`), '--level', '1');   // the half-size level the game samples below zoom 1
  }
  node('hit2bin.mjs', path.join(data, `stage/stage${id}_hit.hit2`), path.join(s0, `stage${id}_hit.bin`));
  for (const nm of [`stage${id}_far`, `map${id}`]) {   // far backdrop and map screen; 00_02 and 00_11 have no far
    const src = path.join(data, `stage/${nm}.dds`);
    if (fs.existsSync(src)) node('dds2png.mjs', src, path.join(s0, nm + '.png'));
  }
  // start points (x already = raw>>1) for main.gd
  const set = JSON.parse(fs.readFileSync(P(`assets/json/stage/stage${id}_set.json`), 'utf8'));
  fs.writeFileSync(path.join(s0, `stage${id}_start.json`), JSON.stringify(set.spawns) + '\n');
  // full placement data for godot/stage/stage_objects.gd (docs/STAGES.md)
  fs.writeFileSync(path.join(s0, `stage${id}_set.json`), JSON.stringify({ spawns: set.spawns, statScale: set.statScale, statScaleHard: (() => { const hp = P(`assets/json/stage/stage${id}_set_hard.json`); return fs.existsSync(hp) ? JSON.parse(fs.readFileSync(hp, "utf8")).statScale : undefined; })(), zones: set.zones, enemies: set.enemies, objects: set.objects }) + '\n');
  // Hard variant (the exe loads `_set_hard.dat` when save byte 0xfc4 is set, 0x82594ca8): same layout, own enemies / objects / floats; docs/HARD_MODE.md
  { const hp = P(`assets/json/stage/stage${id}_set_hard.json`); if (fs.existsSync(hp)) { const h = JSON.parse(fs.readFileSync(hp, 'utf8')); fs.writeFileSync(path.join(s0, `stage${id}_set_hard.json`), JSON.stringify({ spawns: h.spawns, statScale: h.statScale, zones: h.zones, enemies: h.enemies, objects: h.objects }) + '\n'); } }
  // Survival arena (SURVIVAL.md "Arena"): the exe loads stage/survival_set(_hard).dat for stage index 0 (stage00_00) in play mode 2 (0x82592b18); same layout as the chapter sets
  if (id === "00_00") for (const nm of ["survival_set", "survival_set_hard"]) { const sp = P(`assets/json/stage/${nm}.json`); if (fs.existsSync(sp)) { const h = JSON.parse(fs.readFileSync(sp, "utf8")); fs.writeFileSync(path.join(s0, `${nm}.json`), JSON.stringify({ spawns: h.spawns, statScale: h.statScale, zones: h.zones, enemies: h.enemies, objects: h.objects }) + '\n'); } }
}

// ---- DLC stage packages (docs/DLC.md): Map Pack + Extra Stages -> chapters 7-11 ----
// Each package's stageNN_def.dat holds the same 0x98-byte record as the exe stage table (name, map, u32 index = chapter, bgm cue, boss cue).
async function dlcStages() {
  const zips = DLC.filter((p) => /Extra Stage|Map Pack/i.test(p.name)).map((p) => p.file);
  if (!zips.length) { log('5d  no DLC stage packages in game/, skipping'); return; }
  log(`5d  DLC stages: ${zips.length} packages -> godot/assets/stageNN_MM, stage_bgm.json, DLC music`);
  const bgmPath = P('godot/assets/stage_bgm.json'); const sb = fs.existsSync(bgmPath) ? JSON.parse(fs.readFileSync(bgmPath, 'utf8')) : {};
  const chapters = {}; const cues = new Set(); const sounds = [];
  fs.mkdirSync(P('assets/json/stage'), { recursive: true });
  for (const [i, z] of zips.entries()) {
    const ex = path.join(WORK, 'dlc', String(i));
    if (FORCE || !fs.existsSync(path.join(ex, 'data'))) {
      node('stfs_extract.mjs', await rawPackage(z, path.join(WORK, 'dlcpkg')), ex);
      fs.rmSync(path.join(WORK, 'dlcpkg'), { recursive: true, force: true });
    }
    const data = path.join(ex, 'data'); const sdir = path.join(data, 'stage');
    // opdObject props (docs/gimmicks/opdObject.md build list 1): data/gimmick/opdobj/p_opdobj*.opd of the DLC packs -> godot/assets/gimmicks/opdobj/<name>
    const odir = path.join(data, 'gimmick', 'opdobj');
    for (const f of fs.existsSync(odir) ? fs.readdirSync(odir).filter((f) => /^p_opdobj\d+_\d+\.opd$/i.test(f)) : [])
      node('opd2godot.mjs', path.join(odir, f), P('godot/assets/gimmicks/opdobj', f.replace(/\.opd$/i, '')));
    for (const f of fs.existsSync(sdir) ? fs.readdirSync(sdir).filter((f) => /^stage\d\d_def\.dat$/.test(f)) : []) {
      const d = fs.readFileSync(path.join(sdir, f)); const str = (o, n) => { let e = o; while (e < o + n && d[e]) e++; return d.toString('latin1', o, e); };
      const id = str(0, 16).slice(5); const bgm = str(0x38, 32), boss = str(0x58, 32);
      if (!/^\d\d_\d\d$/.test(id) || !fs.existsSync(path.join(sdir, `stage${id}_hit.hit2`))) continue;
      node('setdat.mjs', '--dir', sdir, P('assets/json/stage'));
      stageToGodot(id, data);
      sb[id] = { bgm, boss, marker: [d.readUInt32BE(0x28), d.readUInt32BE(0x2c)] }; chapters[id] = d.readUInt32BE(0x20);   // u32 at 0x20 = chapter number (1-6 in the exe table, 7-11 here)
      if (!sounds.includes(path.join(data, 'sound'))) sounds.push(path.join(data, 'sound'));
      cues.add(bgm); cues.add(boss);
    }
  }
  fs.writeFileSync(bgmPath, JSON.stringify(sb, null, 1) + '\n');
  fs.writeFileSync(P('godot/assets/stage_chapters_dlc.json'), JSON.stringify(chapters, null, 1) + '\n');
  log('5d  stage -> chapter:', JSON.stringify(chapters));
  if (NO_AUDIO) { log('5d  DLC music skipped (--no-audio)'); return; }
  // cues from base banks are copied from assets/audio; the rest are DLC banks
  const loopsPath = P('godot/assets/audio/bgm.json'); const loops = fs.existsSync(loopsPath) ? JSON.parse(fs.readFileSync(loopsPath, 'utf8')) : {};
  const baseMan = fs.existsSync(P('assets/audio/manifest.json')) ? JSON.parse(fs.readFileSync(P('assets/audio/manifest.json'), 'utf8')).banks : {};
  for (const c of cues) if (!loops[c] && baseMan[c] && fs.existsSync(P(`assets/audio/${c}/${c}.ogg`))) {   // base-game cue (e.g. the map pack's BGM_2_2)
    fs.copyFileSync(P(`assets/audio/${c}/${c}.ogg`), P(`godot/assets/audio/${c}.ogg`));
    loops[c] = { rate: baseMan[c][0].rate, loopStart: baseMan[c][0].oggLoopStart };
  }
  for (const sd of sounds) {
    const od = P('assets/audio_dlc', path.basename(path.dirname(path.dirname(sd))));
    for (const c of cues) if (fs.existsSync(path.join(sd, c + '.xwb')) && !loops[c]) {
      node('convert_audio.mjs', sd, od, c);
      const w = JSON.parse(fs.readFileSync(path.join(od, 'manifest.json'), 'utf8')).banks[c][0];
      fs.copyFileSync(path.join(od, c, c + '.ogg'), P(`godot/assets/audio/${c}.ogg`));
      loops[c] = { rate: w.rate, loopStart: w.oggLoopStart };
    }
  }
  fs.writeFileSync(loopsPath, JSON.stringify(loops, null, 1) + '\n');
}

// ---- DLC item tables (docs/DLC_TABLES.md, DLC_IDS.md): data/item/*_dlcNN.dat -> assets/json/<table>_dlc_named.json ----
// Global id of DLC row i = kind base + H + i, H = file header word 0x0c (DLC_IDS.md section 2), so each row carries `local` = H + i and
// ItemCatalog places it at that index after the base rows. Row layout = the base *_named.json record (id/text_id + oXX s16 columns for
// the tables whose base record starts with the id pair, oXX from 0x00 for weapons and subweapons) plus name / desc / package.
const DLC_ITEM_TABLES = ['weaponset', 'guardset', 'subweaponset', 'soulset', 'learningset', 'glyphset', 'specialset', 'useset'];
const ID_PAIR = new Set(['guardset', 'soulset', 'learningset', 'glyphset', 'specialset', 'useset']);   // base records start with {id, text_id}
// Extract every non-music DLC package (package name order -> _scratch/rebuild/dlcpk/00..) once; returns the root, or null when game/ has none.
async function dlcExtractAll() {
  const zips = DLC.map((p) => p.file);
  if (!zips.length) return null;
  const root = path.join(WORK, 'dlcpk');
  for (const [i, z] of zips.entries()) {
    const ex = path.join(root, String(i).padStart(2, '0'));
    if (FORCE || !fs.existsSync(path.join(ex, 'data'))) {
      const tmp = path.join(WORK, 'dlcpkg_items');
      node('stfs_extract.mjs', await rawPackage(z, tmp), ex);
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  }
  return root;
}
async function dlcItems() {
  const root = await dlcExtractAll();
  if (!root) { log('5e  no DLC packages in game/, skipping DLC items'); return; }
  log(`5e  DLC item tables: ${fs.readdirSync(root).length} packages -> assets/json/<table>_dlc_named.json`);
  const dec = path.join(WORK, 'dlc_decoded');
  fs.rmSync(dec, { recursive: true, force: true });
  node('decode_dlc_tables.mjs', root, dec);
  for (const dir of ['assets/json', 'godot/assets/json']) {
    fs.mkdirSync(P(dir), { recursive: true });
    fs.copyFileSync(path.join(dec, 'bgm_dlc.json'), P(dir, 'bgm_dlc.json'));
  }
  for (const t of DLC_ITEM_TABLES) {
    const files = fs.readdirSync(dec).filter((f) => f.startsWith(t + '_dlc') && f.endsWith('.json')).sort();   // package number order
    const records = [];
    for (const f of files) {
      const j = JSON.parse(fs.readFileSync(path.join(dec, f), 'utf8'));
      for (const r of j.records) {
        const row = {};
        if (ID_PAIR.has(t)) { row.id = r.documented.stored_id; row.text_id = r.documented.stored_text_id; }
        for (const [k, v] of Object.entries(r.raw)) { if (!ID_PAIR.has(t) || parseInt(k.slice(1), 16) >= 8) row[k] = v; }
        row.name = r.name; row.desc = r.desc; row.package = Number(j.package); row.local = j.header_0x0c_raw + r.index;
        records.push(row);
      }
    }
    records.sort((a, b) => a.local - b.local);
    const out = JSON.stringify({ table: t, source: 'DLC packages (docs/DLC_TABLES.md)', records });
    fs.writeFileSync(P('assets/json', t + '_dlc_named.json'), out);
    fs.mkdirSync(P('godot/assets/json'), { recursive: true });
    fs.writeFileSync(P('godot/assets/json', t + '_dlc_named.json'), out);
  }
}

// ---- eraseWall DLC pictures (docs/gimmicks/eraseWall.md fix 1): data/gimmick/ewall/ewall<p0>_<p1>.dds of the DLC packs (03_00..02 in 00_09, 07_00..01 in 00_11) -> godot/assets/gimmicks/ewall/<name>.png ----
async function dlcEwall() {
  const root = await dlcExtractAll();
  if (!root) { log('5g  no DLC packages in game/, skipping the eraseWall pictures'); return; }
  log('5g  DLC eraseWall pictures -> godot/assets/gimmicks/ewall');
  fs.mkdirSync(P('godot/assets/gimmicks/ewall'), { recursive: true });
  for (const pk of fs.readdirSync(root).sort()) {
    const dd = path.join(root, pk, 'data', 'gimmick', 'ewall');
    for (const f of fs.existsSync(dd) ? fs.readdirSync(dd).filter((f) => /^ewall\d+_\d+\.dds$/i.test(f)) : [])
      node('dds2png.mjs', path.join(dd, f), P('godot/assets/gimmicks/ewall', f.replace(/\.dds$/i, '.png')));
  }
}

// ---- DLC character packs (docs/DLC_CHARACTERS.md): file inventory, player_<name>.def, text, sprites -> godot/assets/players (+ fx/weapon), anim maps -> animmap.json ----
async function dlcCharacters() {
  const root = await dlcExtractAll();
  if (!root) { log('5f  no DLC packages in game/, skipping DLC characters'); return; }
  log('5f  DLC characters: sprites -> godot/assets/players + fx/weapon, anim maps -> players/animmap.json, assets/json/dlc_characters.json');
  fs.mkdirSync(P('godot/assets/players'), { recursive: true });
  node('dlc_characters.mjs', root, ROOT);
  fs.mkdirSync(P('godot/assets/json'), { recursive: true });   // BelmontWhip reads the DLC skill-id lists in the packaged build
  fs.copyFileSync(P('assets/json/dlc_characters.json'), P('godot/assets/json/dlc_characters.json'));
  fs.copyFileSync(P('assets/json/text_en.json'), P('godot/assets/json/text_en.json'));   // GameText (menu text category 16: difficulty labels, HARD_MODE.md H9)
  // Retro subweapon shot sprites (DLC pack 04 "Origins", package dir 02: data/skill/UY0a = dagger, axe, boomerang, fire bomb; docs/RETRO_SUBWEAPONS.md)
  const uy0a = path.join(root, '02', 'data', 'skill', 'UY0a', 'p_uy0a.opd');
  if (fs.existsSync(uy0a)) node('opd2godot.mjs', uy0a, P('godot/assets/fx/skill/uy0a'));
  // Shanoa DLC glyph shot sprites (docs/attacks/glyph/globus.md, acerbatus.md, luminatio.md): p_ram13 (Globus), p_ram12 (Acerbatus), p_ram06 (Luminatio), p_ram0c / p_ram0d (Dextro / Sinestro Custos, custos.md), found in whichever pack holds them
  for (const [sub, nm] of [['shot/ram13', 'ram13'], ['shot/RAM12', 'ram12'], ['skill/ram06', 'ram06'], ['skill/ram0C', 'ram0c'], ['skill/ram0D', 'ram0d']]) {
    for (const pk of fs.readdirSync(root).sort()) {
      const f = path.join(root, pk, 'data', ...sub.split('/'), 'p_' + nm + '.opd');
      if (fs.existsSync(f)) { node('opd2godot.mjs', f, P('godot/assets/fx/skill/dlc_' + nm)); break; }
    }
  }
  // Soma DLC soul shot sprites (docs/attacks/soul/ukoback.md, warg.md, fish-head.md, killer-fish.md, gaibon.md): p_ub08, p_ub07, p_ub0f, p_ub18, p_gs14 -> fx/skill/dlc_<name>
  for (const [sub, nm] of [['shot/UB08', 'ub08'], ['shot/UB07', 'ub07'], ['shot/UB0F', 'ub0f'], ['shot/UB18', 'ub18'], ['shot/GS14', 'gs14']]) {
    for (const pk of fs.readdirSync(root).sort()) {
      const f = path.join(root, pk, 'data', ...sub.split('/'), 'p_' + nm + '.opd');
      if (fs.existsSync(f)) { node('opd2godot.mjs', f, P('godot/assets/fx/skill/dlc_' + nm)); break; }
    }
  }
  // DLC character voice banks (Yoko's VX_YOKO, Maria's VX_MARIA, Simon's VX_CIMON, Richter's VX_RICHTER, Julius's VX_JULIUS; DLL bank path vt+0x448; docs/characters/yoko.md / maria.md / simon.md / richter.md / julius.md step 9): converted like the base banks, then se2godot copies the VX_YOK_* / VX_MAR_* / VX_CIM_* / VX_RIC_* / VX_JUL_* cues
  if (!NO_AUDIO) {
    let any = false;
    for (const pk of fs.readdirSync(root).sort()) {
      const sd = path.join(root, pk, 'data', 'sound');
      for (const bank of ['VX_YOKO', 'VX_MARIA', 'VX_CIMON', 'VX_RICHTER', 'VX_JULIUS'])
        if (fs.existsSync(path.join(sd, bank + '.xwb'))) { node('convert_audio.mjs', sd, P('assets/audio_dlc', pk), bank); any = true; }
      // DLC enemy voice banks (DLL sound records {cue name, x, y}: VX_EN_ANFAUGLIR, VX_EN_BEELZEBUB, the FcDracula voices): one output folder per bank,
      // because convert_audio.mjs rewrites its folder's manifest.json on every call
      for (const bank of ['VX_ENEMY_ANFAUGLIR', 'VX_ENEMY_BEELZEBUB', 'VX_ENEMY_FC_DRACULA'])
        if (fs.existsSync(path.join(sd, bank + '.xwb'))) { node('convert_audio.mjs', sd, P('assets/audio_dlc', pk + '_' + bank), bank); any = true; }
    }
    const pe = path.join(WORK, 'default.pe');
    if (any && fs.existsSync(pe)) node('se2godot.mjs', pe, P('assets/audio'), P('godot/assets/audio'));
  }
}

// DLC enemy sprite sets: every data/enemy/DLL_*/p_*.opd of every DLC package -> godot/assets/enemies_dlc/<pkg NN>/<dll_folder>/<id>/ (+ index.json per package).
// Separate from the base bake (4b) so index.json of godot/assets/enemies stays as it is. Audit: tools/enemy_audit.mjs, docs/CHAPTER2_ENEMIES.md.
async function dlcEnemies() {
  const root = await dlcExtractAll();
  if (!root) { log('5g  no DLC packages in game/, skipping DLC enemies'); return; }
  log('5g  DLC enemy sprites -> godot/assets/enemies_dlc/<package>/<dll folder>/<id>');
  for (const pk of fs.readdirSync(root).sort()) {
    const src = path.join(root, pk, 'data/enemy');
    if (!fs.existsSync(src) || !fs.readdirSync(src).some((d) => /^DLL_/i.test(d))) continue;
    node('bake_opd_tree.mjs', src, P('godot/assets/enemies_dlc', pk));
    for (const f of fs.readdirSync(src).filter((x) => /^EnemyParam\d+\.dat$/i.test(x))) node('dlc_enemyparam.mjs', path.join(src, f), P('godot/assets/json'));   // DLC EnemyParam rows (stats of the DLL_* classes)
  }
}

// ---- pipeline ----
async function rebuild() {
  if (!ZIP || !fs.existsSync(ZIP)) throw new Error(`game package not found below ${GAME}${ZIP ? ': ' + ZIP : ''}. Copy the XBLA package (${'652844FE3155A56E8CE9CA6EF3D78208784BB55558'}) or its zip into game/, see ASSETS.md`);
  const ex = path.join(WORK, 'extracted'); const data = path.join(ex, 'data');
  const mark = path.join(ex, '.title_update');
  if (FORCE || !fs.existsSync(path.join(data, 'sound'))) {
    log(`1/6 STFS extract ${path.relative(ROOT, ZIP)}`);
    const pkg = await rawPackage(ZIP, path.join(WORK, 'pkg'));
    node('stfs_extract.mjs', pkg, ex);
    fs.rmSync(path.join(WORK, 'pkg'), { recursive: true, force: true });
    fs.rmSync(mark, { force: true });
  } else log('1/6 extracted files present, skipping (use --force)');
  if (TU) await applyTitleUpdate(ex, mark);
  else log('1b  no title update (--no-tu or no TU_* file below game/): assets = launch version');

  log('2/6 tables + text -> assets/json');
  fs.mkdirSync(P('assets/json'), { recursive: true });
  node('decode_tables.mjs', data, P('assets/json'));
  node('decode_text.mjs', data, P('assets/json'));
  node('join_text.mjs', P('assets/json'));
  node('enemyparam_decode.mjs', P('assets/json'));
  node('setdat.mjs', '--dir', path.join(data, 'stage'), P('assets/json/stage'));
  log('2b  item set tables -> godot/assets/items (chest contents, docs/STAGES.md treasureBox)');
  fs.mkdirSync(P('godot/assets/items'), { recursive: true });
  for (const t of ['weaponset', 'guardset', 'subweaponset', 'soulset', 'darkmagicset', 'martialartsset', 'useset']) fs.copyFileSync(P('assets/json', t + '.json'), P('godot/assets/items', t + '.json'));
  log('2c  item catalog tables -> godot/assets/json (ItemCatalog / SomaSouls read them in the packaged build)');
  fs.mkdirSync(P('godot/assets/json'), { recursive: true });
  for (const t of ['weaponset_named', 'guardset_named', 'subweaponset_named', 'soulset_named', 'darkmagicset_named', 'specialset_named', 'learningset_named', 'glyphset_named', 'martialartsset_named', 'useset_named', 'spiritset_named', 'beast4set_named', 'personalskillset', 'weaponskillset', 'unionset_named', 'player_default', 'EnemyParam_named']) fs.copyFileSync(P('assets/json', t + '.json'), P('godot/assets/json', t + '.json'));

  if (NO_AUDIO) log('3/6 audio skipped (--no-audio)');
  else { log('3/6 audio -> assets/audio (needs ffmpeg + vgmstream-cli)'); node('convert_audio.mjs', path.join(data, 'sound'), P('assets/audio')); }

  log('4/6 Soma sprite -> godot/assets/soma (indexed frames + palette.png, docs/SPRITES.md)');
  node('opd2godot.mjs', path.join(data, 'opd/player/soma/p_soma.opd'), P('godot/assets/soma'), '--check');
  log('4b  all enemy/boss sprites -> godot/assets/enemies (indexed + EnemyParam stats, docs/ENEMIES.md)');
  node('enemies2godot.mjs', data, P('assets/json/EnemyParam_named.json'), P('godot/assets/enemies'));
  log('4c  jnt2 joint skeletons -> godot/assets/enemies/<id>/skeleton.json (docs/JNT2.md)');
  node('jnt2.mjs', '--dir', data, P('godot/assets/enemies'));

  log('4c  player + attack/effect sprites -> godot/assets/players, godot/assets/fx/<folder> (docs/SPRITE_ASSETS.md)');
  node('bake_opd_tree.mjs', path.join(data, 'opd/player'), P('godot/assets/players'), '--flat', '--skip', 'soma');
  for (const f of ['weapon', 'skill', 'glyph', 'common', 'surface']) node('bake_opd_tree.mjs', path.join(data, 'opd', f), P('godot/assets/fx', f));
  log('4d  player DLL anim id -> OPD anim maps -> godot/assets/players/animmap.json (docs/CHARACTERS.md)');
  node('animmap.mjs', path.join(data, 'player_dll'), P('godot/assets/players/animmap.json'));

  log('5/6 all base stages -> godot/assets (stage00_00 -> stage00, others -> stageNN_MM)');
  for (const id of ['00_00', '00_01', '00_02', '00_05', '00_07', '00_08']) stageToGodot(id, data);

  log('5b  gimmicks, UI, title, fonts -> godot/assets/{gimmicks,gimmicks_arc,ui} (docs/UI_AND_GIMMICKS.md)');
  node('ui2godot.mjs', data, P('godot/assets'), '--tmp', path.join(WORK, 'ui_tmp'));

  // Survival HUD crown (docs/SURVIVAL.md "HUD: the crown"): data/player/SurvivalCrown.dds -> godot/assets/ui/menu/SurvivalCrown.png (the HUD reads UI textures from there)
  { const cs = path.join(data, 'player/SurvivalCrown.dds'); if (fs.existsSync(cs)) node('dds2png.mjs', cs, P('godot/assets/ui/menu/SurvivalCrown.png')); }

  log('5c  bestiary pictures -> godot/assets/ui/dictionary/enemy_NNN.png (Monster Compendium, docs/MENU_REFERENCE.md)');
  fs.mkdirSync(P('godot/assets/ui/dictionary'), { recursive: true });
  for (let n = 0; n < 53; n++) {
    const nm = 'enemy_' + String(n).padStart(3, '0'), src = path.join(data, 'opd/enemy/dictionary', nm + '.dds');
    if (fs.existsSync(src)) node('dds2png.mjs', src, P('godot/assets/ui/dictionary', nm + '.png'));
  }

  // Game Over / Failed splash banner (docs/menus/game-over.md MN-game-over-1): data/opd/surface/gameover/gameover_<l>.dds (1056 x 960, A R G B bytes; dds2png reads byte 0 as alpha) -> godot/assets/ui/gameover/
  fs.mkdirSync(P('godot/assets/ui/gameover'), { recursive: true });
  for (const l of ['j', 'e', 'd', 'f', 's', 'i']) {
    const src = path.join(data, 'opd/surface/gameover', `gameover_${l}.dds`);
    if (fs.existsSync(src)) node('dds2png.mjs', src, P('godot/assets/ui/gameover', `gameover_${l}.png`));
  }

  // Summon Spirit trail particle texture (docs/CHARACTERS.md "Alucard spells")
  fs.mkdirSync(P('godot/assets/fx/common'), { recursive: true });
  if (fs.existsSync(path.join(data, 'opd/common/spirit0.dds'))) node('dds2png.mjs', path.join(data, 'opd/common/spirit0.dds'), P('godot/assets/fx/common/spirit0.png'));
  if (fs.existsSync(path.join(data, 'opd/common/kirakira0.dds'))) node('dds2png.mjs', path.join(data, 'opd/common/kirakira0.dds'), P('godot/assets/fx/common/kirakira0.png'));   // Soul Steal sparkle (0x821efc48)
  if (fs.existsSync(path.join(data, 'opd/skill/uy/uy00_bp.dds'))) node('dds2png.mjs', path.join(data, 'opd/skill/uy/uy00_bp.dds'), P('godot/assets/fx/common/uy00_bp.png'));   // Bible flying pages (docs/attacks/subweapon/bible.md BI-P1)
  // Dracula textures (docs/enemies/x1dr00.md): warp_mask.dds + hibashira.dds (boss/x1dr00), es10_01.dds (skill/es) -> godot/assets/fx/dracula/*.png
  fs.mkdirSync(P('godot/assets/fx/dracula'), { recursive: true });
  for (const [rel, out] of [['opd/boss/x1dr00/warp_mask.dds', 'warp_mask'], ['opd/boss/x1dr00/hibashira.dds', 'hibashira'], ['opd/skill/es/es10_01.dds', 'es10_01'], ['opd/boss/DRA3/DRA3_wing.dds', 'dra3_wing']])   // dra3_wing: Dracula form 3 wing mesh texture (docs/enemies/DRA3.md "Wing mesh")
    if (fs.existsSync(path.join(data, rel))) node('dds2png.mjs', path.join(data, rel), P('godot/assets/fx/dracula', out + '.png'));
  // Gergoth laser beam object textures (docs/enemies/gergoth.md "Beam draw"): es10_00 cap, es10_01 body, es10_02 rims, es10_03 streaks, es10_04 sparkles, es10_mask;
  // es10_05 = the wall sparks of Soma's Gergoth soul beam (class 0x824b8fa8, docs/attacks/soul/gergoth.md "Draw")
  fs.mkdirSync(P('godot/assets/fx/es10'), { recursive: true });
  for (const n of ['es10_00', 'es10_01', 'es10_02', 'es10_03', 'es10_04', 'es10_05', 'es10_mask'])
    if (fs.existsSync(path.join(data, 'opd/skill/es', n + '.dds'))) node('dds2png.mjs', path.join(data, 'opd/skill/es', n + '.dds'), P('godot/assets/fx/es10', n + '.png'));
  // Dracula form 3 union objects (docs/enemies/DRA3.md "RE pass 4"): Demonic Megiddo dome / particles (sp02_00 / sp02_01), Thor's Hammer lightning strips (sp05_00)
  for (const n of ['sp01_00', 'sp01_01', 'sp01_02', 'sp01_03',   // Bloody Cross (docs/attacks/union/bloody-cross.md)
    'sp04_00', 'sp04_01', 'sp04_02', 'sp04_03', 'sp04_04', 'sp04_05',   // Thunder Cross (docs/attacks/union/thunder-cross.md)
    'sp02_00', 'sp02_01', 'sp05_00', 'sp05_01', 'sp05_04', 'sp05_05', 'sp05_06'])   // sp05_06: the Thor bolt trail strip (DRA3.md "RE pass 8")
    if (fs.existsSync(path.join(data, 'opd/skill/sp', n + '.dds'))) node('dds2png.mjs', path.join(data, 'opd/skill/sp', n + '.dds'), P('godot/assets/fx/dracula', n + '.png'));

  // stage -> BGM cue table from default.xex (docs/AUDIO.md "Stage BGM"); needs no audio tools
  const pe = path.join(WORK, 'default.pe');
  node('xex_extract.mjs', path.join(ex, 'default.xex'), pe);
  fs.mkdirSync(P('godot/assets'), { recursive: true });
  node('stagebgm.mjs', pe, P('godot/assets/stage_bgm.json'));
  if (!NO_AUDIO) {
    log('6/6 stage BGM oggs + loop points -> godot/assets/audio');
    fs.mkdirSync(P('godot/assets/audio'), { recursive: true });
    const sb = JSON.parse(fs.readFileSync(P('godot/assets/stage_bgm.json'), 'utf8'));
    const man = JSON.parse(fs.readFileSync(P('assets/audio/manifest.json'), 'utf8')).banks;
    const loops = {};
    // result jingles of the stage end (docs/menus/game-over.md MN-game-over-4): BGM_005 / BGM_006 Success, BGM_008..BGM_012 Failed
    const jingles = ['BGM_005', 'BGM_006', 'BGM_008', 'BGM_009', 'BGM_010', 'BGM_011', 'BGM_012'];
    for (const c of new Set([...Object.values(sb).flatMap((v) => [v.bgm, v.boss, v.extra].filter(Boolean)), ...jingles])) {
      fs.copyFileSync(P(`assets/audio/${c}/${c}.ogg`), P(`godot/assets/audio/${c}.ogg`));
      const w = man[c][0];
      const mc = JSON.parse(fs.readFileSync(P('assets/audio/manifest.json'), 'utf8')); const cu = mc.cues.find((x) => x.name === c);
      loops[c] = { rate: w.rate, loopStart: w.oggLoopStart, db: cu ? cueGainDb(mc, cu) : 0 };   // samples on the OGG timeline (AUDIO.md)
    }
    fs.writeFileSync(P('godot/assets/audio/bgm.json'), JSON.stringify(loops, null, 1) + '\n');
    log('6b  sound effects (SE_*_Preset) + sound id table -> godot/assets/audio/se, se.json (docs/AUDIO.md)');
    node('se2godot.mjs', pe, P('assets/audio'), P('godot/assets/audio'));
  } else log('6/6 godot audio skipped');
  await dlcItems();
  await dlcCharacters();
  await dlcEwall();
  await dlcEnemies();
  await dlcStages();   // after the base BGM table / bgm.json are written: it merges its cues in
  log('done. Run with --verify to compare against tools/assets.sha256');
}

function listPackages() {
  log(`game files below ${GAME}:`);
  log(`  game          ${basePkg ? path.relative(GAME, basePkg.file) : 'MISSING'}`);
  log(`  title update  ${TU ? path.relative(GAME, TU) : 'none (assets = launch version)'}`);
  for (const p of DLC) log(`  DLC           ${p.name.replace('Castlevania - Harmony of Despair - ', '').replace(' (World) (Addon)', '')}  (${path.relative(GAME, p.file)})`);
  if (!DLC.length) log('  DLC           none');
}
if (flag('--list')) listPackages();
else if (flag('--verify')) verify();
else if (flag('--update-manifest')) updateManifest();
else if (flag('--dlc-characters-only')) dlcCharacters().catch((e) => { console.error(e.message); process.exit(1); });
else if (flag('--dlc-ewall-only')) dlcEwall().catch((e) => { console.error(e.message); process.exit(1); });
else if (flag('--dlc-enemies-only')) dlcEnemies().catch((e) => { console.error(e.message); process.exit(1); });
else if (flag('--dlc-only')) dlcStages().then(dlcItems).then(dlcCharacters).then(dlcEwall).then(dlcEnemies).catch((e) => { console.error(e.message); process.exit(1); });
else rebuild().catch((e) => { console.error(e.message); process.exit(1); });
