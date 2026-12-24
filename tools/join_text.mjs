// Add name/desc (from text_<lang>.json) to decoded tables -> <table>_named.json. Mapping verified by spot checks, see docs/DATA_TABLES.md.
// Usage: node tools/join_text.mjs <json dir> [lang=en]
import fs from 'node:fs'; import path from 'node:path';
const dir = process.argv[2], lang = process.argv[3] || 'en';
const T = JSON.parse(fs.readFileSync(path.join(dir, `text_${lang}.json`)));
const S = (cat, i) => (i >= 0 && i < T.categories[cat].count) ? T.strings[T.categories[cat].first + i] : null;
// table -> [nameCat, descCat, key(, descKey)]; key = 'index' (record index), 'id', 'text_id' or a field name
// weaponset: rec+0x38 / +0x3c u32 = text refs cat<<16|index (o3a / o3e low halves); 6 text names have no record (roadmap M2/12)
const MAP = { weaponset: [0, 1, 'o3a', 'o3e'], guardset: [2, 3, 'id'], useset: [4, 5, 'text_id'], subweaponset: [13, 14, 'o24'],
  soulset: [13, 14, 'id'], glyphset: [13, 14, 'id'], spiritset: [13, 14, 'id'], learningset: [13, 14, 'id'], martialartsset: [13, 14, 'id'],
  unionset: [13, 14, 'id'], beast4set: [13, 14, 'id'], darkmagicset: [13, 14, 'id'], specialset: [4, 5, 'id'], weaponskillset: [13, 14, 'id'] };
for (const [t, [nc, dc, key, dkey = key]] of Object.entries(MAP)) {
  const j = JSON.parse(fs.readFileSync(path.join(dir, t + '.json')));
  j.records.forEach((r, i) => { const k = key === 'index' ? i : r[key], d = dkey === 'index' ? i : r[dkey]; r.name = S(nc, k); r.desc = S(dc, d); });
  fs.writeFileSync(path.join(dir, t + '_named.json'), JSON.stringify(j));
}
const e = JSON.parse(fs.readFileSync(path.join(dir, 'EnemyParam.json')));
// o02 is the bestiary picture number (data/opd/enemy/dictionary/enemy_%03d.dds), NOT the text index.
// Hand-checked asset -> text cat 9 index (picture + sprite viewed side by side, cat 10 description read; see docs/DATA_TABLES.md s6).
// [textIndex, confidence]: C = CONFIRMED (picture, sprite and description agree), L = LIKELY (picture order / asset name only).
const ENEMY_TEXT = {
  sf_une: [0, 'C'], sf_bor: [1, 'L'], armc02: [2, 'C'], medusa: [3, 'C'], zombi: [4, 'C'], eye: [5, 'C'], boosk: [6, 'C'],
  ya_skl: [7, 'C'], nirus: [8, 'L'], spec00: [9, 'C'], imp: [10, 'C'], fu_he: [11, 'C'], fu_sg: [12, 'C'], halfh: [13, 'C'],
  succ: [14, 'C'], fm68: [15, 'C'], buer: [16, 'C'], axe_am: [17, 'C'], amala: [18, 'C'], maze: [19, 'L'], syoku: [21, 'C'],
  harpy: [22, 'C'], oferia: [23, 'C'], pros: [24, 'C'], matan0: [26, 'C'], cyupa: [27, 'C'], honeb: [28, 'C'], majo: [29, 'C'],
  snip0: [30, 'C'], troop: [31, 'C'], YA_SK7: [32, 'L'], sakyu: [33, 'C'], wdrag: [34, 'C'], disk00: [35, 'C'], ent: [36, 'C'],
  sedm: [37, 'C'], thdm: [38, 'C'], frdm: [39, 'C'], minoHD: [40, 'C'], evil: [41, 'L'], grasha: [42, 'C'], frank: [43, 'C'],
  mimi00: [44, 'C'], dula00: [45, 'C'], final: [46, 'C'], fafni: [47, 'C'], puppet: [48, 'C'], last: [49, 'C'], brau: [53, 'C'],
  death: [54, 'C'], x1dr00: [55, 'C'], x1dr01: [55, 'L'], DRA3: [55, 'L'],
};
// 'syoku' (rec 13) = text 21 Man-eating Plant (bestiary picture enemy_020 shows the plant, description agrees; 2026-11-02). 'man','mum','yeti','arlau' dirs: no picture / not matched -> unknown. Names are unique per row except as listed.
e.records.forEach(r => {
  const m = ENEMY_TEXT[r.name] || ENEMY_TEXT[r.name.replace(/00$/, '')];
  r.text_index = m ? m[0] : null; r.name_confidence = m ? (m[1] === 'C' ? 'CONFIRMED' : 'LIKELY') : 'unknown';
  r.display_name = m ? S(9, m[0]) : null; r.desc = m ? S(10, m[0]) : null;
});
fs.writeFileSync(path.join(dir, 'EnemyParam_named.json'), JSON.stringify(e));
console.log('ok');
