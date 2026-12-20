// Decode the DLC item tables (data/item/*_dlcNN.dat) to JSON, one file per table per package.
// Usage: node tools/decode_dlc_tables.mjs <DLC root> [out dir=assets/json/dlc]
// <DLC root> = folder of extracted DLC packages (tools/stfs_extract.mjs output), one subfolder per package,
// each with data/item/ and data/text/. Layouts: docs/DLC_TABLES.md. Output is generated and git-ignored (assets/).
// record.index = position in its file. Stored id fields are kept as found; no global ids are assigned.
import fs from 'node:fs'; import path from 'node:path';

const [root, outArg] = process.argv.slice(2);
if (!root) { console.error('usage: decode_dlc_tables.mjs <DLC root> [out dir]'); process.exit(1); }
const outDir = outArg || 'assets/json/dlc';
fs.mkdirSync(outDir, { recursive: true });

// magic -> table and record size. Same magics and sizes as the base tables (docs/DATA_TABLES.md section 2).
const TABLES = {
  WEPN: { table: 'weaponset', size: 150 }, GURD: { table: 'guardset', size: 78 }, SOUL: { table: 'soulset', size: 60 },
  USEI: { table: 'useset', size: 58 }, SWPN: { table: 'subweaponset', size: 70 }, GLYP: { table: 'glyphset', size: 62 },
  LERN: { table: 'learningset', size: 58 }, SPCL: { table: 'specialset', size: 54 }, WSKL: { table: 'weaponskillset', size: 54 },
};
const hex = n => n.toString(16).padStart(2, '0');
const u32 = (b, o) => b.readUInt32BE(o), u16 = (b, o) => b.readUInt16BE(o), s16 = (b, o) => b.readInt16BE(o);

// Text: data/text/textresNN_en.txrc, same format as tools/decode_text.mjs (obfuscated, see docs/DATA_TABLES.md section 1).
function readText(file) {
  const b = fs.readFileSync(file);
  if (b.slice(0, 4).toString() !== 'TXRC') throw new Error('bad TXRC magic: ' + file);
  const k = b.readInt8(7), catOff = b.readUInt32BE(0x10), idxOff = b.readUInt32BE(0x14), dataOff = b.readUInt32BE(0x18);
  const ncat = b.readUInt16BE(b.readUInt32BE(0x0c));
  const cats = [];
  for (let c = 0; c < ncat; c++) cats.push({ count: u16(b, catOff + 4 * c), first: u16(b, catOff + 4 * c + 2) });
  const strings = [];
  for (let i = 0; i < (dataOff - idxOff) / 4; i++) {
    const w = u32(b, idxOff + 4 * i), len = w >>> 22, off = (w & 0x3fffff) + dataOff, o = Buffer.alloc(len);
    for (let j = 0; j < len; j++) { const p = off + j; o[j] = b[p] ^ ((k * Math.floor(p / 3) + b.readInt8(4 + (p % 3))) & 255); }
    strings.push(o.toString('utf8'));
  }
  return { cats, strings };
}
// Text lookup: cat/index -> string, or null for empty or NO_DATA slots.
function text(t, cat, idx) {
  if (!t || !t.cats[cat] || idx < 0 || idx >= t.cats[cat].count) return null;
  const s = t.strings[t.cats[cat].first + idx];
  return s && s !== 'NO_DATA' ? s : null;
}

// Documented fields (code-confirmed for the base tables; DLC rows assumed to use the same layout, see DLC_TABLES.md).
// Anything not listed stays in `raw` as an oXX s16 column.
const DOC = {
  weaponset: (b, o) => ({
    model_or_anim_id: u32(b, o), item_type: u32(b, o + 4), element_flags: u32(b, o + 8), attack_object: u16(b, o + 0x0c),
    bonus_str: u16(b, o + 0x0e), bonus_int: u16(b, o + 0x10), bonus_con: u16(b, o + 0x12), bonus_mnd: u16(b, o + 0x14), bonus_lck: u16(b, o + 0x16),
    hp: u16(b, o + 0x18), mp: u16(b, o + 0x1a), atk_min: u16(b, o + 0x1c), atk_max: u16(b, o + 0x1e), def: u16(b, o + 0x20),
    price_tentative: b.readInt32BE(o + 0x30), mp_cost: u16(b, o + 0x24), class_plus_1: u16(b, o + 0x2a),
  }),
  subweaponset: (b, o) => ({ mp_cost: u16(b, o + 0x10), name_index: u16(b, o + 0x24) }),
  soulset: (b, o) => ({
    stored_id: u32(b, o), stored_text_id: u32(b, o + 4), effect_class_inferred: u16(b, o + 0x0c),
    mp_cost: u16(b, o + 0x2a), soul_type: u16(b, o + 0x30),
  }),
  guardset: (b, o) => ({ stored_id: u32(b, o), stored_text_id: u32(b, o + 4), effect_type: u16(b, o + 0x0e), effect_value: s16(b, o + 0x2c) }),
  useset: (b, o) => ({ stored_id: u32(b, o), stored_text_id: u32(b, o + 4) }),
  glyphset: (b, o) => ({ stored_id: u32(b, o), stored_text_id: u32(b, o + 4) }),
  learningset: (b, o) => ({ stored_id: u32(b, o), stored_text_id: u32(b, o + 4) }),
  specialset: (b, o) => ({ stored_id: u32(b, o), stored_text_id: u32(b, o + 4) }),
  weaponskillset: (b, o) => ({ stored_id: u32(b, o), stored_text_id: u32(b, o + 4) }),
};
// Name/desc join per table: [name cat, desc cat, key] where key 'index' = record index, else the stored field name.
const JOIN = {
  weaponset: [0, 1, 'ref'], subweaponset: [13, 14, 'name_index'], guardset: [2, 3, 'stored_id'], useset: [4, 5, 'stored_text_id'],
  soulset: [13, 14, 'stored_id'], glyphset: [13, 14, 'stored_id'], learningset: [13, 14, 'stored_id'], specialset: [13, 14, 'stored_id'],
  weaponskillset: [13, 14, 'stored_id'],
};

const warnings = [];
const index = [];
for (const pkg of fs.readdirSync(root).sort()) {
  const itemDir = path.join(root, pkg, 'data', 'item');
  if (!fs.existsSync(itemDir)) continue;
  for (const f of fs.readdirSync(itemDir).sort()) {
    const m = f.match(/^(\w+)_dlc(\d\d)\.dat$/);
    if (!m) { warnings.push(`${pkg}/${f}: not a *_dlcNN.dat name, skipped`); continue; }
    const nn = m[2], textFile = path.join(root, pkg, 'data', 'text', `textres${nn}_en.txrc`);
    const t = fs.existsSync(textFile) ? readText(textFile) : null;
    if (!t) warnings.push(`${f}: no textres${nn}_en.txrc, names left null`);
    const b = fs.readFileSync(path.join(itemDir, f));
    const magic = b.slice(0, 4).toString('latin1'), spec = TABLES[magic];
    // Header words 0x0c and 0x10: base files hold 0 in both. DLC files hold a nonzero word at 0x0c (raw, see DLC_TABLES.md).
    const out = { file: f, package: nn, magic, version: u32(b, 4), count: u32(b, 8), recordSize: null, table: spec ? spec.table : null,
      header_0x0c_raw: u32(b, 12), header_0x10_raw: u32(b, 16) };
    if (!spec) { out.error = 'unknown magic ' + magic; index.push({ file: f, error: out.error }); warnings.push(`${f}: ${out.error}`); continue; }
    const body = b.length - 20;
    if (body % out.count !== 0 || body / out.count !== spec.size) {
      out.error = `size mismatch: ${b.length} bytes, ${out.count} records, expected ${spec.size}-byte records`;
      index.push({ file: f, error: out.error }); warnings.push(`${f}: ${out.error}`); continue;
    }
    out.recordSize = spec.size;
    if (out.header_0x10_raw !== 0) warnings.push(`${f}: header word 0x10 is not zero`);
    const [nameCat, descCat, key] = JOIN[spec.table];
    out.nameJoin = key === 'ref' ? `textres${nn}_en cat (u32 at +0x38 >>> 16) index (low 16 bits); desc +0x3c`
      : `textres${nn}_en cat ${nameCat} (name) / ${descCat} (desc) at ${key === 'index' ? 'record index' : key}`;
    out.records = [];
    for (let r = 0; r < out.count; r++) {
      const o = 20 + r * spec.size, rec = { index: r, documented: DOC[spec.table](b, o), raw: {} };
      for (let i = 0; i < spec.size; i += 2) rec.raw['o' + hex(i)] = s16(b, o + i);
      let nameRef, descRef;
      if (key === 'ref') { nameRef = u32(b, o + 0x38); descRef = u32(b, o + 0x3c); }
      else { const k = key === 'index' ? r : rec.documented[key]; nameRef = descRef = k; }
      if (key === 'ref') {
        rec.name = text(t, nameRef >>> 16, nameRef & 0xffff); rec.desc = text(t, descRef >>> 16, descRef & 0xffff);
      } else {
        rec.name = text(t, nameCat, nameRef); rec.desc = text(t, descCat, descRef);
      }
      out.records.push(rec);
    }
    // Self-checks: soul_type is one of 21/22/23 (base table, docs/DATA_TABLES.md section 2).
    if (spec.table === 'soulset') {
      for (const rec of out.records) if (![21, 22, 23].includes(rec.documented.soul_type)) warnings.push(`${f} record ${rec.index}: soul_type ${rec.documented.soul_type} outside 21-23`);
    }
    const stem = f.replace(/\.dat$/, '');
    fs.writeFileSync(path.join(outDir, stem + '.json'), JSON.stringify(out, null, 1));
    index.push({ file: f, package: nn, table: spec.table, version: out.version, count: out.count, recordSize: spec.size, output: stem + '.json' });
    console.log(`${f}: v${out.version} ${out.count} x ${spec.size}, named ${out.records.filter(r => r.name).length}`);
  }
}
fs.writeFileSync(path.join(outDir, 'index.json'), JSON.stringify(index, null, 1));
// DLC music (docs/menus/sound-settings.md MN-sound-settings-6): data/sound/bgmNN_def.dat = 0x24-byte records {u32 text id (cat = bits 16..23,
// index = low 16 bits, in textresNN_en), char[32] cue name}; the Music Settings list appends them after the 17 base cues. Match the PS3 folder order for two-digit package numbers. Xbox uses mount order.
const bgm = [];
for (const pkg of fs.readdirSync(root)) {
  const sd = path.join(root, pkg, 'data', 'sound');
  for (const f of fs.existsSync(sd) ? fs.readdirSync(sd) : []) {
    const m = f.match(/^bgm(\d+)_def\.dat$/);
    if (!m) continue;
    const nn = m[1], textFile = path.join(root, pkg, 'data', 'text', `textres${nn}_en.txrc`);
    const t = fs.existsSync(textFile) ? readText(textFile) : null;
    const b = fs.readFileSync(path.join(sd, f));
    for (let o = 0; o + 0x24 <= b.length; o += 0x24) {
      const id = u32(b, o), cue = b.slice(o + 4, o + 0x24).toString('latin1').replace(/\0.*$/s, '');
      bgm.push({ package: Number(nn), text_id: id, cue, name: text(t, (id >>> 16) & 0xff, id & 0xffff) });
    }
  }
}
bgm.sort((a, b) => a.package - b.package);
fs.writeFileSync(path.join(outDir, 'bgm_dlc.json'), JSON.stringify({ source: 'DLC data/sound/bgmNN_def.dat', records: bgm }, null, 1));
console.log(`bgm_dlc.json: ${bgm.length} DLC songs`);
for (const w of warnings) console.warn('warning: ' + w);
const errors = index.filter(e => e.error).length;
console.log(`${index.length - errors} tables decoded, ${errors} failed, ${warnings.length} warnings`);
if (errors) process.exitCode = 1;
