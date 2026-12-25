// Godot's texture import option "process/fix_alpha_border" (on by default) overwrites the colour of every pixel with alpha < 20 by its nearest solid neighbour.
// Our PNGs carry the original texels (palettes: one entry per pixel, alpha 17 = level 1 of 15; soft glows), so the option must be off: with it the faint edges of
// smoke, sparks and explosions took the green key colour of the palette (docs/SPRITES.md "Godot import"). New imports take the default from project.godot
// [importer_defaults]; this tool sets it in the *.png.import files that exist (then run Godot once with --import).
// Exception, on: the full-colour menu art below ui/. The original draws it 1:1 at 1080p; we scale it with linear filtering, which would pull the black of its empty
// texels into the outlines.
// Usage: node tools/fix_imports.mjs [--check]     --check: only count, exit 1 when some are wrong
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DIR = [path.join(ROOT, 'godot/godot/assets'), path.join(ROOT, 'godot/assets')].find((d) => fs.existsSync(path.join(d, 'fx')));
const check = process.argv.includes('--check');
let seen = 0, wrong = 0;
const walk = (d) => {
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name);
    if (e.isDirectory()) walk(p);
    else if (e.name.endsWith('.png.import')) {
      const s = fs.readFileSync(p, 'utf8'); seen++;
      const rel = path.relative(DIR, p).split(path.sep).join('/');
      const want = `process/fix_alpha_border=${rel.startsWith('ui/') && !/palette/.test(e.name) ? 'true' : 'false'}`;
      if (s.includes(want)) continue;
      wrong++;
      if (!check) fs.writeFileSync(p, s.replace(/process\/fix_alpha_border=(true|false)/, want));
    }
  }
};
if (!DIR) { console.error('no generated assets found'); process.exit(1); }
walk(DIR);
console.log(`${seen} texture imports, ${wrong} with the wrong fix_alpha_border${check || !wrong ? '' : ' (set; now run Godot with --import)'}`);
process.exit(check && wrong ? 1 : 0);
