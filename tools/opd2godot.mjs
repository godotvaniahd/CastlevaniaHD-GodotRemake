// Bake one OPD object into per-frame PNGs + JSON for Godot.
//   node tools/opd2godot.mjs <path/to/p_x.opd> <outdir> [--rgb] [--pal N] [--gray] [--preview] [--only-sheet prefix] [--check] [--part-pngs 2,5] [--layer-split]
// Default (indexed): <outdir>/frames/NNN.png = per pixel R = low byte, G = high byte of the palette-bank entry 16*palette+v (each 8x8 cell of a CSR sheet
//   draws with the palette row of its part, record byte +14), A = 0 where transparent; <outdir>/palette.png = the object's .col as a 4096x1 RGBA texture; object.json
//   (+ "palette":"palette.png", "indexed":true). Rendered by godot/formats/palette_sprite.gdshader. See docs/SPRITES.md.
// --rgb: old coloured frames (debug/previews; --pal N picks one palette for all cells, --gray = grey ramp).
// --check: after baking, decode the written index PNGs + palette.png and compare every pixel with the direct RGB colour (exit 1 on mismatch).
import fs from 'fs'; import path from 'path'; import zlib from 'zlib';
import { parseOpd } from './opdinfo.mjs'; import { decodeCsr } from './csr2png.mjs'; import { parseCol } from './col.mjs';
const crcT = new Uint32Array(256).map((_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc = b => { let c = ~0; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return ~c >>> 0; };
const chunk = (t, d) => { const o = Buffer.alloc(12 + d.length); o.writeUInt32BE(d.length); o.write(t, 4); d.copy(o, 8); o.writeUInt32BE(crc(o.subarray(4, 8 + d.length)), 8 + d.length); return o; };
const rgbaPng = (w, h, px) => { const raw = Buffer.alloc((w*4 + 1) * h); for (let y = 0; y < h; y++) Buffer.from(px.buffer, y*w*4, w*4).copy(raw, y*(w*4+1)+1);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]); };

const [,, opdPath, outDir, ...rest] = process.argv;
const RGB = rest.includes('--rgb'), CHECK = rest.includes('--check');
const partPngs = new Set((rest.includes('--part-pngs') ? rest[rest.indexOf('--part-pngs') + 1] : '').split(',').filter(Boolean).map(Number));   // frames whose parts are also written one by one (frames/NNN_pK.png), for enemies that fling a frame apart (Yorick frame 20)
const LAYER = rest.includes('--layer-split');   // cape-style frames whose parts carry layers 0 and 1 (part record byte 14): also write frames/NNN_l0.png / NNN_l1.png (same box as the frame, only that layer's parts) and a 5th `parts` entry = the layer (Astarte's cape, docs/enemies/asyu.md Stage C1)
const palOver = rest.indexOf('--pal') >= 0 ? +rest[rest.indexOf('--pal') + 1] : null, gray = rest.includes('--gray');
const dir = path.dirname(opdPath), o = parseOpd(fs.readFileSync(opdPath));
const sheets = o.sheets.map(n => { const f = fs.readdirSync(dir).find(x => x.toLowerCase() === n.toLowerCase() || x.toLowerCase() === n.toLowerCase() + '.csr'); if (!f) { console.warn('missing sheet', n); return null; } return decodeCsr(fs.readFileSync(path.join(dir, f))); });
const lf = n => fs.readdirSync(dir).find(x => x.toLowerCase() === n.toLowerCase());
const colName = o.names.find(n => /\.col$/i.test(n)), colFile = (colName && lf(colName)) || fs.readdirSync(dir).find(x => /\.col$/i.test(x));
if (!colFile) console.warn('no .col palette found, using grey');
const col = colFile ? parseCol(fs.readFileSync(path.join(dir, colFile))) : null;
// The palette row of a pixel = part record byte +14 (`layer` in opdinfo.mjs): the exe's frame compositors 0x823d42b0 / 0x823d55a8 write byte x 16 + pixel and never read the
// sheet's table A (docs/SPRITES.md; fixed 2026-12-25, 2387 of 32297 parts had another row).
const color = (v, s, p) => { if (v === 0) return [0, 0, 0, 0]; if (gray || !col) { const g = s.bpp === 4 ? v * 17 : v; return [g, g, g, 255]; }
  const pal = palOver ?? p.layer; return col.color(pal, v); };
const entryOf = (v, p) => 16 * p.layer + v;   // palette-bank entry (bank has 4096 entries)
fs.mkdirSync(path.join(outDir, 'frames'), { recursive: true });
const raw = [], only = rest.includes('--only-sheet') ? rest[rest.indexOf('--only-sheet') + 1].toLowerCase() : null;
const frames = o.entries.map((e, i) => {
  if (!e.parts.length) return { png: null, ox: 0, oy: 0, w: 0, h: 0, boxes: e.boxes, name: e.name, px: e.pivot.x, py: e.pivot.y };
  let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  for (const p of e.parts) { x0 = Math.min(x0, p.ox); y0 = Math.min(y0, p.oy); x1 = Math.max(x1, p.ox + p.w); y1 = Math.max(y1, p.oy + p.h); }
  const W = x1 - x0, H = y1 - y0, px = new Uint8Array(W * H * 4), ix = new Uint8Array(W * H * 4);
  for (const p of e.parts) { const s = sheets[p.sheet]; if (!s) continue;
    for (let y = 0; y < p.h; y++) for (let x = 0; x < p.w; x++) {
      const sy = p.sy + (p.flag & 1 ? p.h - 1 - y : y), sx = p.sx + (p.flag & 2 ? p.w - 1 - x : x); if (sy >= s.H || sx >= s.W) continue;
      const v = s.px[sy*s.W + sx]; if (!v) continue; const c = color(v, s, p), d = ((p.oy - y0 + y) * W + (p.ox - x0 + x)) * 4; px.set(c, d);
      const e = entryOf(v, p) % 4096; ix.set([e & 255, e >> 8, 0, 255], d); } }
  if (partPngs.has(i)) e.parts.forEach((p, k) => { const s = sheets[p.sheet]; if (!s) return; const pp = new Uint8Array(p.w * p.h * 4), pi = new Uint8Array(p.w * p.h * 4);
    for (let y = 0; y < p.h; y++) for (let x = 0; x < p.w; x++) { const sy = p.sy + (p.flag & 1 ? p.h - 1 - y : y), sx = p.sx + (p.flag & 2 ? p.w - 1 - x : x); if (sy >= s.H || sx >= s.W) continue; const v = s.px[sy*s.W + sx]; if (!v) continue; const d = (y * p.w + x) * 4; pp.set(color(v, s, p), d); const en = entryOf(v, p) % 4096; pi.set([en & 255, en >> 8, 0, 255], d); }
    fs.writeFileSync(path.join(outDir, `frames/${String(i).padStart(3, '0')}_p${k}.png`), rgbaPng(p.w, p.h, RGB ? pp : pi)); });
  if (LAYER && e.parts.some(p => p.layer === 0) && e.parts.some(p => p.layer === 1)) for (const L of [0, 1]) { const lx = new Uint8Array(W * H * 4);
    for (const p of e.parts) { if (p.layer !== L) continue; const s = sheets[p.sheet]; if (!s) continue;
      for (let y = 0; y < p.h; y++) for (let x = 0; x < p.w; x++) {
        const sy = p.sy + (p.flag & 1 ? p.h - 1 - y : y), sx = p.sx + (p.flag & 2 ? p.w - 1 - x : x); if (sy >= s.H || sx >= s.W) continue;
        const v = s.px[sy*s.W + sx]; if (!v) continue; const en = entryOf(v, p) % 4096; lx.set([en & 255, en >> 8, 0, 255], ((p.oy - y0 + y) * W + (p.ox - x0 + x)) * 4); } }
    fs.writeFileSync(path.join(outDir, `frames/${String(i).padStart(3, '0')}_l${L}.png`), rgbaPng(W, H, lx)); }
  raw[i] = { W, H, px, ix }; const png = `frames/${String(i).padStart(3, '0')}.png`; fs.writeFileSync(path.join(outDir, png), rgbaPng(W, H, RGB ? px : ix));
  return { png, ox: x0, oy: y0, w: W, h: H, boxes: e.boxes, name: e.name, px: e.pivot.x, py: e.pivot.y, parts: e.parts.map(p => LAYER ? [p.ox - x0, p.oy - y0, p.w, p.h, p.layer] : [p.ox - x0, p.oy - y0, p.w, p.h]) };   // px/py = frame pivot (SPRITES.md); parts = [x, y, w, h] of each part inside the baked PNG, in OPD (draw) order
});
if (rest.includes('--preview')) { // contact sheet of first 48 frames, 3x, on a dark background -> preview.png
  const S = 3, CW = 72*S, CH = 72*S, cols = 8, list = raw.filter((f, i) => f && (!only || o.entries[i].parts.some(p => (o.sheets[p.sheet] || '').toLowerCase().startsWith(only)))).slice(0, 48), rows = Math.ceil(list.length / cols), PW = cols*CW, PH = rows*CH, pv = new Uint8Array(PW*PH*4);
  for (let i = 0; i < PW*PH; i++) pv.set([40, 40, 56, 255], i*4);
  list.forEach((f, k) => { const bx = (k % cols)*CW, by = Math.floor(k / cols)*CH;
    for (let y = 0; y < Math.min(f.H, 72); y++) for (let x = 0; x < Math.min(f.W, 72); x++) { const a = (y*f.W + x)*4; if (!f.px[a+3]) continue;
      for (let dy = 0; dy < S; dy++) for (let dx = 0; dx < S; dx++) pv.set(f.px.subarray(a, a+4), ((by + y*S + dy)*PW + bx + x*S + dx)*4); } });
  fs.writeFileSync(path.join(outDir, 'preview.png'), rgbaPng(PW, PH, pv)); }
const palPx = new Uint8Array(4096 * 4); if (col) col.entries.forEach((c, i) => palPx.set(c, i * 4));
if (!RGB) fs.writeFileSync(path.join(outDir, 'palette.png'), rgbaPng(4096, 1, palPx));
const meta = RGB ? {} : { indexed: true, palette: 'palette.png', paletteName: colFile || null };
fs.writeFileSync(path.join(outDir, 'object.json'), JSON.stringify({ source: path.basename(opdPath), tickRate: 60, ...meta, frames, anims: o.anims }));
if (CHECK && !RGB) { // decode our own PNGs (filter 0, RGBA8) and compare with the direct colour path
  const dec = f => { const b = fs.readFileSync(f); let p = 8, idat = [], w = 0, h = 0; while (p < b.length) { const n = b.readUInt32BE(p), t = b.toString('latin1', p + 4, p + 8); if (t === 'IHDR') { w = b.readUInt32BE(p + 8); h = b.readUInt32BE(p + 12); } if (t === 'IDAT') idat.push(b.subarray(p + 8, p + 8 + n)); p += 12 + n; }
    const r = zlib.inflateSync(Buffer.concat(idat)), out = Buffer.alloc(w * h * 4); for (let y = 0; y < h; y++) r.copy(out, y * w * 4, y * (w * 4 + 1) + 1, (y + 1) * (w * 4 + 1)); return out; };
  const pal = dec(path.join(outDir, 'palette.png')); let bad = 0, n = 0;
  raw.forEach((f, i) => { if (!f) return; const d = dec(path.join(outDir, frames[i].png));
    for (let k = 0; k < f.W * f.H; k++) { n++; const a = d[k*4+3], e = d[k*4] | d[k*4+1] << 8; const got = a ? [pal[e*4], pal[e*4+1], pal[e*4+2], 255] : [0, 0, 0, 0]; for (let c = 0; c < 4; c++) if (got[c] !== f.px[k*4+c]) { bad++; break; } } });
  console.log(`check: ${n} px, ${bad} mismatches`); if (bad) process.exit(1); }
console.log(`${opdPath}: ${frames.length} frames, ${o.anims.length} anims -> ${outDir}`);
