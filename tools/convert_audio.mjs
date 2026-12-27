// Convert all XACT wave banks (+ names from sound banks) to OGG.
// Usage: node tools/convert_audio.mjs <extracted data/sound dir> <outdir> [bankFilter]
// Output: <outdir>/<xwb name>/<cue name>.ogg  + <outdir>/manifest.json   (needs ffmpeg with libvorbis in PATH)
// AUDIO_META_ONLY=1: no decoding; re-reads the XSBs and merges the cue fields (rpc, instanceLimit / fades / instanceFlags) into the existing manifest.json
import fs from 'node:fs';
import path from 'node:path';
import { parseXwb } from './xwb.mjs';
import { parseXsb, xactDb } from './xsb.mjs';
import { parseXgs } from './xgs.mjs';

import { spawnSync } from 'node:child_process';

// Decoder: vgmstream-cli (exact XMA2 decode incl. final frames; ffmpeg's xma2 decoder drops the last ~768 samples
// and fails on ~4% of streams with ffmpeg 4.x). Encoder: ffmpeg + libvorbis; 2048 silent samples are appended
// because ffmpeg's libvorbis wrapper loses up to ~256 samples at the tail (manifest 'samples' is the true length).
const VGM = process.env.VGMSTREAM || 'vgmstream-cli';
const META = process.env.AUDIO_META_ONLY === '1';
if (!META && spawnSync(VGM, ['-h']).error) { console.error('vgmstream-cli not found; set VGMSTREAM=<path> or add it to PATH'); process.exit(1); }
if (!META && spawnSync('ffmpeg', ['-version']).error) { console.error('ffmpeg not found'); process.exit(1); }

const [, , srcDir, outDir, filter] = process.argv;
if (!srcDir || !outDir) { console.error('usage: convert_audio.mjs <sounddir> <outdir> [filter]'); process.exit(1); }
const xwbs = fs.readdirSync(srcDir).filter((f) => f.endsWith('.xwb') && (!filter || f.includes(filter)));
const xsbs = fs.readdirSync(srcDir).filter((f) => f.endsWith('.xsb')).map((f) => ({ f, x: parseXsb(fs.readFileSync(path.join(srcDir, f))) }));

// bank name -> wave index -> [cue names]
const cueMap = {};
const cues = {};
for (const { f, x } of xsbs) {
  for (const c of x.cues) {
    const waves = (c.sound?.waves || []).map((w) => ({ bank: x.waveBanks[w.bank], wave: w.wave }));
    const sd = c.sound;
    cues[`${f}:${c.name}`] = { sb: f, name: c.name, volume: sd?.volume, volumeDb: sd && +xactDb(sd.volume).toFixed(3), pitch: sd?.pitch, priority: sd?.priority, ...(sd?.rpc ? { rpc: true } : {}), category: sd?.category, waves,
      ...(c.instanceLimit !== undefined ? { instanceLimit: c.instanceLimit, fadeInMs: c.fadeIn, fadeOutMs: c.fadeOut, instanceFlags: c.instanceFlags } : {}),
      ...(sd?.clips ? { clips: sd.clips.map((k) => ({ volume: k.volume, volumeDb: +xactDb(k.volume).toFixed(3), events: k.events })) } : {}),
      ...(c.variations ? { variations: c.variations.map((v) => ({ weightMin: v.weightMin, weightMax: v.weightMax, volume: v.sound.volume, category: v.sound.category, clips: v.sound.clips })) } : {}) };
    for (const w of waves) ((cueMap[w.bank] ??= {})[w.wave] ??= []).push(c.name);
  }
}

if (META) {
  const mp = path.join(outDir, 'manifest.json'), man = JSON.parse(fs.readFileSync(mp, 'utf8'));
  let n = 0;
  for (const c of man.cues) { const s = cues[`${c.sb}:${c.name}`]; if (!s) continue; delete c.rpc; for (const k of ['clips', 'variations', 'rpc', 'instanceLimit', 'fadeInMs', 'fadeOutMs', 'instanceFlags']) if (s[k] !== undefined) c[k] = s[k]; n++; }
  fs.writeFileSync(mp, JSON.stringify(man, null, 1));
  console.log('meta merged into', n, 'cues');
  process.exit(0);
}

function vgmLoop(xwbPath, index) {
  // loop points on the decoded-PCM timeline (XWB header values minus the XMA start skip, 384 samples)
  const m = String(spawnSync(VGM, ['-m', '-s', String(index + 1), xwbPath]).stdout);
  const g = (k) => m.match(new RegExp(k + ": (\\d+) samples"))?.[1];
  const total = +m.match(/stream total samples: (\d+)/)[1];
  return g('loop start') ? { loopStart: +g('loop start'), loopEnd: +g('loop end'), total } : { total };
}

function decodeEntry(xwbPath, index, outOgg, trimTo) {
  // vgmstream stream index is 1-based; -i ignores loop points so the full play region is written once
  const d = spawnSync(VGM, ['-i', '-s', String(index + 1), '-p', xwbPath], { maxBuffer: 1 << 29 });
  if (d.status !== 0 || !d.stdout.length) throw new Error('vgmstream failed: ' + String(d.stderr).slice(0, 200));
  const q = process.env.OGG_QUALITY || '6';
  const e = spawnSync('ffmpeg', ['-v', 'error', '-y', '-i', 'pipe:0', '-af', (trimTo ? `atrim=end_sample=${trimTo},` : '') + 'apad=pad_len=2048', '-c:a', 'libvorbis', '-q:a', q, outOgg], { input: d.stdout, maxBuffer: 1 << 28 });
  if (e.status !== 0) throw new Error('ffmpeg failed: ' + String(e.stderr).slice(0, 200));
}

const manifest = { banks: {}, cues: [] };
for (const f of xwbs) {
  const buf = fs.readFileSync(path.join(srcDir, f));
  const x = parseXwb(buf);
  const dir = path.join(outDir, path.basename(f, '.xwb'));
  fs.mkdirSync(dir, { recursive: true });
  const used = new Set();
  const list = [];
  for (const e of x.entries) {
    const names = cueMap[x.bankName]?.[e.index] || [];
    let base = names[0] || `${x.bankName}_${String(e.index).padStart(3, '0')}`;
    let n = base, k = 2;
    while (used.has(n.toLowerCase())) n = `${base}_${k++}`;
    used.add(n.toLowerCase());
    const out = path.join(dir, n + '.ogg');
    let error;
    const lp = vgmLoop(path.join(srcDir, f), e.index);
    // looped waves are cut at the loop end: Godot's AudioStreamOggVorbis has no loop end, XACT never plays past it
    if (!fs.existsSync(out)) { try { decodeEntry(path.join(srcDir, f), e.index, out, lp.loopEnd); } catch (err) { error = String(err.message).slice(0, 200); console.warn('FAIL', out, error.split('\n')[0]); } }
    list.push({ index: e.index, file: `${path.basename(f, '.xwb')}/${n}.ogg`, cues: names, channels: e.channels, rate: e.rate, samples: e.duration, ...(error ? { error } : {}), loopStart: e.loopStart, loopLength: e.loopLength, oggSamples: lp.loopEnd ?? lp.total, ...(lp.loopEnd ? { oggLoopStart: lp.loopStart, oggLoopEnd: lp.loopEnd } : {}) });
  }
  manifest.banks[x.bankName] = list;
  console.log(f, x.entries.length, 'entries');
}
manifest.cues = Object.values(cues).map((c) => ({ ...c, waves: c.waves.map((w) => ({ ...w, file: manifest.banks[w.bank]?.[w.wave]?.file })) }));
const xgsPath = path.join(srcDir, 'DHD_Sound.xgs');
if (fs.existsSync(xgsPath)) { const g = parseXgs(fs.readFileSync(xgsPath)); manifest.categories = g.categories; manifest.rpc = g.rpc; manifest.variables = g.variables; fs.writeFileSync(path.join(outDir, 'DHD_Sound.xgs.json'), JSON.stringify(g, null, 1)); }
fs.writeFileSync(path.join(outDir, 'manifest.json'), JSON.stringify(manifest, null, 1));
