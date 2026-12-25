// Non-character graphics -> godot/assets: stage objects (data/gimmick), UI (data/menu, data/opd/menu, data/opd/title, arcs), bitmap fonts (.kbf).
//   node tools/ui2godot.mjs <extracted data dir> <godot assets dir> [--tmp <dir>]
// Output (docs/UI_AND_GIMMICKS.md):
//   gimmicks/<rel dir>/            every data/gimmick tree: .opd -> indexed frames (opd2godot.mjs; a dir with several OPDs gets one subdir per OPD),
//                                  .dds -> .png (RGBA)
//   ui/menu/*.png                  data/menu/*.dds
//   ui/opd_menu/<opd>/, ui/title/<opd>/   data/opd/menu, data/opd/title OPD objects (indexed + palette.png)
//   ui/title/*.png, ui/arc/...     DDS inside title_*.arc, seq_logo.arc, cell*.arc, viscera/sp00/wpicture arcs
//   ui/fonts/<name>.fnt + .png     font.arc .kbf -> BMFont text format (Godot imports .fnt directly)
import fs from 'fs'; import path from 'path'; import { spawnSync } from 'child_process'; import { fileURLToPath } from 'url';
import { decodeDDS, png } from './dds2png.mjs';
const T = path.dirname(fileURLToPath(import.meta.url));
const [,, DATA, OUT, ...rest] = process.argv;
const TMP = rest.includes('--tmp') ? rest[rest.indexOf('--tmp') + 1] : path.join(OUT, '..', '..', '_scratch', 'ui_tmp');
const warn = []; let nDds = 0, nOpd = 0;
const walk = (d, o = []) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); e.isDirectory() ? walk(p, o) : o.push(p); } return o; };
const run = (script, ...a) => { const r = spawnSync(process.execPath, [path.join(T, script), ...a], { stdio: ['ignore', 'ignore', 'pipe'] }); if (r.status !== 0) throw new Error(script + ' ' + a.join(' ') + ': ' + r.stderr); return String(r.stderr); };
function dds(src, dst) { try { fs.mkdirSync(path.dirname(dst), { recursive: true }); fs.writeFileSync(dst, png(decodeDDS(fs.readFileSync(src)))); nDds++; } catch (e) { warn.push(`dds ${src}: ${e.message}`); } }
function opd(src, dst) { try { const w = run('opd2godot.mjs', src, dst); if (w.trim()) warn.push(`${path.basename(src)}: ${w.trim().split('\n').join('; ')}`); nOpd++; } catch (e) { warn.push(String(e.message).split('\n')[0]); } }
// all OPDs and DDS below srcDir -> dstDir (same relative layout; several OPDs in one dir -> one subdir each)
function tree(srcDir, dstDir) {
  const files = walk(srcDir), byDir = new Map();
  for (const f of files) { const d = path.dirname(f); if (!byDir.has(d)) byDir.set(d, []); byDir.get(d).push(f); }
  for (const [d, fs_] of byDir) {
    const rel = path.relative(srcDir, d), opds = fs_.filter((f) => /\.opd$/i.test(f));
    for (const f of opds) opd(f, opds.length === 1 ? path.join(dstDir, rel) : path.join(dstDir, rel, path.basename(f, path.extname(f))));
    for (const f of fs_.filter((f) => /\.dds$/i.test(f))) dds(f, path.join(dstDir, rel, path.basename(f, path.extname(f)) + '.png'));
  }
}
// .kbf font metrics + atlas -> BMFont text. Format: docs/UI_AND_GIMMICKS.md.
function kbf(kbfFile, ddsFile, outBase) {
  const b = fs.readFileSync(kbfFile); if (b.toString('latin1', 0, 3) !== 'kbf') throw new Error('not kbf');
  const t = decodeDDS(fs.readFileSync(ddsFile)), n = b.readUInt32BE(0x14), cw = b[0x0d], cy = b[0x0f], ch = b[0x0f], cols = Math.floor(t.w / cw);   // atlas pitch: x = byte 0x0d, y = byte 0x0f (line height; 0x0e scrambles mlscv/arrab and shifts heiseigothic rows)
  const rgba = Buffer.alloc(t.w * t.h * 4); for (let i = 0; i < t.w * t.h; i++) { rgba[i * 4] = rgba[i * 4 + 1] = rgba[i * 4 + 2] = 255; rgba[i * 4 + 3] = t.rgba[i * 4]; }
  fs.mkdirSync(path.dirname(outBase), { recursive: true }); fs.writeFileSync(outBase + '.png', png({ w: t.w, h: t.h, rgba }));
  const bl = []; for (let i = 0; i < n; i++) { const o = 32 + i * 16, cp = b.readUInt32BE(o); if (cp >= 65 && cp <= 90) bl.push(b[o + 7] + b[o + 9]); }   // baseline = bottom of A-Z (median)
  bl.sort((x, y) => x - y); const base = bl.length ? bl[bl.length >> 1] : ch;
  const lines = [`info face="${path.basename(outBase)}" size=${ch} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0`,
    `common lineHeight=${ch} base=${base} scaleW=${t.w} scaleH=${t.h} pages=1 packed=0`, `page id=0 file="${path.basename(outBase)}.png"`, `chars count=${n}`];
  for (let i = 0; i < n; i++) {
    const o = 32 + i * 16, cp = b.readUInt32BE(o), w = b[o + 6], h = b[o + 7], xo = b.readInt8(o + 8), yo = b[o + 9], adv = b[o + 10];
    if (cp > 0x10ffff) continue;
    // 1 px of the (empty) cell border is included on every side that has room: Godot scales bitmap fonts by sampling the glyph rect
    // bilinearly, so a rect cut exactly at the ink hard-clips round bottoms (G O D, overshoot) at sizes below the native one.
    const px = (i % cols) * cw, py = Math.floor(i / cols) * cy, l = 1, r = (w + 2 <= cw) ? 1 : 0, bt = (h + 2 <= cy) ? 1 : 0;
    lines.push(`char id=${cp} x=${px + 1 - l} y=${py + 1 - 1} width=${w + l + r} height=${h + 1 + bt} xoffset=${xo - l} yoffset=${yo - 1} xadvance=${adv} page=0 chnl=15`);
  }
  fs.writeFileSync(outBase + '.fnt', lines.join('\n') + '\n');
}
const arcs = (names, sub) => { for (const a of names) { const d = path.join(TMP, a); fs.rmSync(d, { recursive: true, force: true }); run('unarc.mjs', path.join(DATA, `arc/${a}.arc`), d);
  for (const f of walk(d)) {
    if (/\.dds$/i.test(f)) dds(f, path.join(OUT, sub, a, path.basename(f, '.dds') + '.png'));
    if (/(sp00|wpicture)\.model$/i.test(f)) run('model2json.mjs', f, path.join(OUT, sub, a, path.basename(f, '.model') + '.json'));   // the two meshes the game draws (Holy Cross, warp picture)
  } } };

fs.mkdirSync(TMP, { recursive: true });
tree(path.join(DATA, 'gimmick'), path.join(OUT, 'gimmicks'));
for (const f of fs.readdirSync(path.join(DATA, 'menu'))) if (/\.dds$/i.test(f)) dds(path.join(DATA, 'menu', f), path.join(OUT, 'ui/menu', f.replace(/\.dds$/i, '.png')));
tree(path.join(DATA, 'opd/menu'), path.join(OUT, 'ui/opd_menu'));
tree(path.join(DATA, 'opd/title'), path.join(OUT, 'ui/title'));
// the gimmick arcs (cell*, viscera, sp00, wpicture) hold extra textures/models not present as loose files
arcs(['title_base', 'title_logo_e', 'title_logo_j', 'seq_logo'], 'ui/arc');
arcs(['cell0_00', 'cell0_01', 'cell0_02', 'cell1_00', 'cell1_01', 'cell1_02', 'viscera', 'sp00', 'wpicture'], 'gimmicks_arc');
const fa = path.join(TMP, 'font'); fs.rmSync(fa, { recursive: true, force: true }); run('unarc.mjs', path.join(DATA, 'arc/font.arc'), fa);
const fd = path.join(fa, 'data/font');
for (const f of fs.readdirSync(fd).filter((x) => x.endsWith('.kbf'))) {
  const name = f.replace(/^\d+/, '').replace(/\.kbf$/, ''), tex = path.join(fd, name + '.0.dds');
  try { kbf(path.join(fd, f), tex, path.join(OUT, 'ui/fonts', name)); } catch (e) { warn.push(`kbf ${f}: ${e.message}`); }
}
fs.rmSync(TMP, { recursive: true, force: true });
console.log(`ui2godot: ${nOpd} OPD objects, ${nDds} DDS, ${warn.length} warnings`); for (const w of warn) console.log('  warn:', w);
