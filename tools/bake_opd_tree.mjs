// Bake every OPD in a subtree of data/opd with opd2godot.mjs (indexed frames + palette.png) and write an index.json.
//   node tools/bake_opd_tree.mjs <opd src dir> <out dir> [--flat] [--skip name,name]
// Asset id = lowercase OPD name without "p_". Default layout <out>/<folder>/<id>/ (folder = sub-directory of src); --flat: <out>/<id>/ (players).
// index.json: { assets:[{id, folder, path (relative to <out>), opd, frames, anims, palette}], issues:[{id, reason}] } (docs/SPRITE_ASSETS.md).
import fs from 'fs'; import path from 'path'; import { spawnSync } from 'child_process'; import { fileURLToPath } from 'url';
const [,, src, out, ...rest] = process.argv;
const flat = rest.includes('--flat'), skip = new Set((rest.includes('--skip') ? rest[rest.indexOf('--skip') + 1] : '').split(',').filter(Boolean));
const tool = path.join(path.dirname(fileURLToPath(import.meta.url)), 'opd2godot.mjs');
const PART_PNGS = { ram03: '3', ram02: '1,17', skl_pl: '31' };   // frames whose parts are also baked one by one (opd2godot --part-pngs): the Sea Demon's death debris (p_ram03 frame 3, each cell moves on its own; docs/enemies/sedm.md); Grando's shatter pieces (p_ram02 frame 1, six chunks; docs/attacks/glyph/grando.md GR-S2) and the tip glow's frame 17 (six chunks, GR-T1); the co-op skeleton's bones (p_skl_pl frame 31; docs/COOP.md "Skeleton death")
const assets = [], issues = [], seen = new Set();
const walk = d => fs.readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name)).flatMap(e => e.isDirectory() ? walk(path.join(d, e.name)) : /\.opd$/i.test(e.name) ? [path.join(d, e.name)] : []);
for (const f of walk(src)) {
  const folder = path.relative(src, path.dirname(f)).split(path.sep).join('/').toLowerCase() || '.';
  let id = path.basename(f).toLowerCase().replace(/\.opd$/, '').replace(/^p_/, '');
  if (skip.has(id)) continue;
  const rel = flat ? id : (folder === '.' ? '' : folder + '/') + id;
  if (seen.has(rel)) { issues.push({ id: rel, reason: 'duplicate id, skipped ' + path.basename(f) }); continue; } seen.add(rel);
  const dst = path.join(out, ...rel.split('/')), r = spawnSync(process.execPath, [tool, f, dst, ...(PART_PNGS[id] ? ['--part-pngs', PART_PNGS[id]] : [])], { encoding: 'utf8' });
  if (r.status !== 0) { issues.push({ id: rel, reason: 'bake failed: ' + (r.stderr || r.stdout).trim().split('\n').pop() }); continue; }
  const obj = JSON.parse(fs.readFileSync(path.join(dst, 'object.json'), 'utf8'));
  if (!obj.anims.length) issues.push({ id: rel, reason: 'no anims' });
  if (!obj.frames.some(x => x.png)) issues.push({ id: rel, reason: 'no drawable frames' });
  assets.push({ id, folder, path: rel, opd: path.basename(f), frames: obj.frames.length, anims: obj.anims.length, palette: obj.paletteName });
}
fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(path.join(out, 'index.json'), JSON.stringify({ assets, issues }));
console.log(`${src}: ${assets.length} baked, ${assets.reduce((a, x) => a + x.anims, 0)} anims, ${issues.length} issues`);
