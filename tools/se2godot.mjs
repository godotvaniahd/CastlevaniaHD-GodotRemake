// Sound effects -> godot/assets/audio/se (docs/AUDIO.md "Sound effects in Godot").
// Copies every wave of the SE_*_Preset banks and VX_Enemy_Preset (enemy voices) and VX_SOMA (Soma voices) (from convert_audio.mjs output) and writes se.json:
//   { ids: {"<sound id dec>": cue}, cues: {cue: {files: [ogg...], db: volumeDb, voice?: true, cat, pri, rpc?, lim?, beh?, fi?, fo?}}, cats: {"<index>": {name, lim, beh, fi, fo}} }
//   voice = the cue's XGS category chain reaches "Voice" (Sound Settings Voices slider; the rest follow the SFX slider); cat = XGS category index, pri = sound priority byte,
//   rpc = the sound carries the 5 CameraMode distance curves; lim / beh / fi / fo = complex-cue instance limit, behaviour (instanceFlags >> 3), fade in / out ms;
//   cats = the categories with an instance limit below 255 (AUDIO.md "Instance limits")
// Sound id -> cue name = default.xex name slots (same table as soundids.mjs, 0x821091c0, 0x1683 x 128 bytes).
// Usage: node tools/se2godot.mjs <default.pe> <assets/audio dir> <godot/assets/audio dir>
import fs from 'fs';
import path from 'path';
import { cueGainDb } from './audio_gain.mjs';
const [pe, src, out] = process.argv.slice(2);
const b = fs.readFileSync(pe), B = 0x82000000, T = 0x821091c0, N = 0x1683;
const man = JSON.parse(fs.readFileSync(path.join(src, 'manifest.json'), 'utf8'));
const BANKS = /^(SE_\w+_Preset|VX_Enemy_Preset|VX_SOMA|VX_ALUCARD|VX_JONATHAN|VX_CHARLOTTE|VX_SHANOA|VX_PAPPET|VX_ASH|VX_BRONEL|VX_DEATH|VX_DRA)$/;   // VX_SOMA / VX_ALUCARD / VX_JONATHAN / VX_CHARLOTTE / VX_SHANOA / VX_PAPPET = English voice banks (VX_SOM_* / VX_ALC_* / VX_JON_* / VX_CHA_* / VX_SHA_* / VX_PAPET_* cues); VX_ASH = Astarte (VX_ASH_* cues, docs/enemies/asyu.md); VX_DEATH = Death (VX_DEATH_* cues, docs/enemies/death.md); VX_DRA = Dracula (VX_DRA_* cues, docs/enemies/x1dr00.md)
const cues = {};
const isVoice = (c) => { let i = c.category; for (let n = 0; Number.isInteger(i) && i >= 0 && n < 8; n++) { const k = man.categories?.[i]; if (!k) break; if (k.name === 'Voice') return true; i = k.parent; } return false; };
// loop points of a cue's waves (AUDIO.md: ogg.loop = true; loop_offset = oggLoopStart / rate); omitted when the wave has none
const loopOf = (waves, m = man) => { const ws = waves.map((w) => (m.banks?.[w.bank] ?? []).find((e) => e.index === w.wave)); return ws.every((e) => e && e.oggLoopStart != null && e.rate) ? { loops: ws.map((e) => [e.rate, e.oggLoopStart]) } : {}; };
// instance-limit and RPC fields of a manifest cue (AUDIO.md "Instance limits", "Distance curves")
const limOf = (c) => ({ cat: c.category ?? -1, pri: c.priority ?? 0, ...(c.rpc ? { rpc: true } : {}),
  ...(c.instanceLimit !== undefined && c.instanceLimit < 255 ? { lim: c.instanceLimit, beh: (c.instanceFlags ?? 0) >> 3, fi: c.fadeInMs ?? 0, fo: c.fadeOutMs ?? 0 } : {}) });
const srcOf = {};   // wave file -> absolute source path
for (const c of man.cues) {
  if (!BANKS.test(c.waves?.[0]?.bank ?? '')) continue;
  const files = c.waves.map((w) => w.file.replace(/^\w+\//, ''));
  cues[c.name] = { files, db: cueGainDb(man, c), ...(isVoice(c) ? { voice: true } : {}), ...loopOf(c.waves), ...limOf(c) };   // cue volume + category chain (AUDIO.md)
  for (const w of c.waves) srcOf[w.file.replace(/^\w+\//, '')] = path.join(src, w.file);
}
// DLC character voice banks (assets/audio_dlc/<pack>/, convert_audio.mjs <pack sound dir> <that dir> VX_<NAME>): Yoko VX_YOKO (VX_YOK_* cues), Maria VX_MARIA (VX_MAR_*), Simon VX_CIMON (VX_CIM_DAM only), Richter VX_RICHTER (VX_RIC_* cues), Julius VX_JULIUS (VX_JUL_* cues); DLL bank path vt+0x448
const DLC_BANKS = /^(VX_YOKO|VX_MARIA|VX_CIMON|VX_RICHTER|VX_JULIUS|VX_ENEMY_ANFAUGLIR|VX_ENEMY_BEELZEBUB|VX_ENEMY_FC_DRACULA)$/;   // + DLC enemy voice banks (DLL sound records {cue name, x, y})
const dlcRoot = path.join(src, '..', 'audio_dlc');
for (const d of fs.existsSync(dlcRoot) ? fs.readdirSync(dlcRoot) : []) {
  const mp = path.join(dlcRoot, d, 'manifest.json');
  if (!fs.existsSync(mp)) continue;
  for (const c of JSON.parse(fs.readFileSync(mp, 'utf8')).cues) {
    if (!DLC_BANKS.test(c.waves?.[0]?.bank ?? '') || !c.waves[0].file) continue;
    cues[c.name] = { files: c.waves.map((w) => w.file.replace(/^\w+\//, '')), db: c.volumeDb ?? 0, voice: true, ...loopOf(c.waves), ...limOf(c) };   // DLC banks here are all voice banks
    for (const w of c.waves) srcOf[w.file.replace(/^\w+\//, '')] = path.join(dlcRoot, d, w.file);
  }
}
fs.mkdirSync(path.join(out, 'se'), { recursive: true });
let n = 0;
for (const c of Object.values(cues)) for (const f of c.files) {
  const s = srcOf[f];
  if (!s || !fs.existsSync(s)) throw new Error('missing SE wave ' + f);
  const d = path.join(out, 'se', f);
  if (!fs.existsSync(d)) { fs.copyFileSync(s, d); n++; }
}
const ids = {};
for (let i = 0; i < N; i++) {
  const o = T + 128 * i - B, name = b.toString('latin1', o, b.indexOf(0, o));
  if (cues[name]) ids[i] = name;
}
const cats = {};
for (const k of man.categories ?? []) if (k.instanceLimit < 255) cats[k.index] = { name: k.name, lim: k.instanceLimit, beh: (k.instanceFlags ?? k.instanceBehavior) >> 3, fi: k.fadeInMs, fo: k.fadeOutMs };
// the 5 XGS RPC volume curves in variable order CameraMode_01..05: [[x world px, y dB]...] (point types 0 / 2 / 3 only sit on segment ends: linear)
const curves = (man.rpc ?? []).map((r) => r.points.map((p) => [p.x, +(p.y / 100).toFixed(4)]));
fs.writeFileSync(path.join(out, 'se.json'), JSON.stringify({ ids, cues, cats, curves }) + '\n');
console.log(`se: ${Object.keys(cues).length} cues, ${Object.keys(ids).length} ids, ${n} files copied`);
