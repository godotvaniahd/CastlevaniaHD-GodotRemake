// XACT global settings (DHD_Sound.xgs, Xbox 360 big-endian, format 42) parser. Layout: docs/AUDIO.md.
// Usage: node tools/xgs.mjs <DHD_Sound.xgs> [out.json]
import fs from 'node:fs';
import { xactDb } from './xsb.mjs';

export function parseXgs(buf) {
  if (buf.toString('latin1', 0, 4) !== 'FSGX') throw new Error('not a BE XGS');
  const u8 = (o) => buf[o], u16 = (o) => buf.readUInt16BE(o), u32 = (o) => buf.readUInt32BE(o), f32 = (o) => buf.readFloatBE(o);
  const nCats = u16(0x13), nVars = u16(0x15), nRpc = u16(0x1b), nDspPresets = u16(0x1d), nDspParams = u16(0x1f);
  const catsOff = u32(0x21), varsOff = u32(0x25), catNamesOff = u32(0x39), rpcOff = u32(0x41), varNamesOff = u32(0x3d);
  const strs = (o, n) => { const r = []; let p = o; while (r.length < n) { let e = p; while (buf[e]) e++; r.push(buf.toString('latin1', p, e)); p = e + 1; } return r; };
  const catNames = strs(catNamesOff, nCats), varNames = strs(varNamesOff, nVars);
  const categories = [];
  for (let i = 0; i < nCats; i++) {
    const o = catsOff + i * 10, parent = u16(o + 6), vol = u8(o + 8);
    categories.push({ index: i, name: catNames[i], instanceLimit: u8(o), fadeInMs: u16(o + 1), fadeOutMs: u16(o + 3), instanceFlags: u8(o + 5), instanceBehavior: u8(o + 5) >> 3,
      parent: parent === 0xffff ? -1 : parent, volumeByte: vol, volumeDb: +xactDb(vol).toFixed(3), visibility: u8(o + 9) });
  }
  const variables = [];
  for (let i = 0; i < nVars; i++) {
    const o = varsOff + i * 13;
    variables.push({ index: i, name: varNames[i], flags: u8(o), init: f32(o + 1), min: f32(o + 5), max: f32(o + 9) });
  }
  const rpc = [];
  let p = rpcOff;
  for (let i = 0; i < nRpc; i++) {
    const variable = u16(p), n = u8(p + 2), param = u16(p + 3); p += 5;
    const points = [];
    for (let j = 0; j < n; j++, p += 9) points.push({ x: f32(p), y: f32(p + 4), type: u8(p + 8) });
    rpc.push({ index: i, variable: varNames[variable] ?? variable, parameter: param, points });
  }
  return { categories, variables, rpc, nDspPresets, nDspParams, endOfRpc: p };
}

if (process.argv[1]?.endsWith('xgs.mjs') && process.argv[2]) {
  const x = parseXgs(fs.readFileSync(process.argv[2]));
  const s = JSON.stringify(x, null, 1);
  if (process.argv[3]) fs.writeFileSync(process.argv[3], s); else console.log(s);
}
