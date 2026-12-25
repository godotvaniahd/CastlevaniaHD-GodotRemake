// KTMDL (.model, big-endian) -> JSON mesh: node tools/model2json.mjs <in.model> <out.json>
// Format as far as decoded (docs/gimmicks/warpFrame.md "wpicture.model (KTMDL) decoded"): magic "KTMDL" + 3 NUL, u32 vertex count at 0x1e4, u32 index count at 0x204, vertex block at 0x3d0, 20 bytes each
// {float x, y, z, u32 packed normal (x 11 bits, y 11 bits, z 10 bits, signed), half u, half v}, then (16-byte aligned) the big-endian u16 indices of one TRIANGLE STRIP (joined by repeated indices).
// Checked on wpicture.model (214 vertices, 421 indices) and sp00.model (537 / 910, Holy Cross's golden cross). The JSON holds a triangle list.
import fs from 'fs';
const [,, inp, outp] = process.argv;
const b = fs.readFileSync(inp);
if (b.toString('latin1', 0, 5) !== 'KTMDL') throw new Error('not a KTMDL file');
const V0 = 0x3d0, NV = b.readUInt32BE(0x1e4), STRIDE = 20, I0 = V0 + ((NV * STRIDE + 15) & ~15), NI = b.readUInt32BE(0x204);
const half = (h) => { const s = h >> 15 ? -1 : 1, e = (h >> 10) & 31, m = h & 1023; return e === 0 ? s * 2 ** -14 * (m / 1024) : e === 31 ? (m ? NaN : s * Infinity) : s * 2 ** (e - 15) * (1 + m / 1024); };
const sx = (v, bits) => { const m = (1 << bits) - 1, h = 1 << (bits - 1); v &= m; return (v >= h ? v - (1 << bits) : v) / (h - 1); };
const positions = [], normals = [], uvs = [];
for (let i = 0; i < NV; i++) {
  const o = V0 + i * STRIDE, n = b.readUInt32BE(o + 12);
  positions.push(b.readFloatBE(o), b.readFloatBE(o + 4), b.readFloatBE(o + 8));
  normals.push(sx(n, 11), sx(n >>> 11, 11), sx(n >>> 22, 10));
  uvs.push(half(b.readUInt16BE(o + 16)), half(b.readUInt16BE(o + 18)));
}
const strip = [], indices = [];
for (let i = 0; i < NI; i++) strip.push(b.readUInt16BE(I0 + i * 2));
for (let i = 0; i + 2 < NI; i++) {
  const [p, q, r] = i % 2 ? [strip[i + 1], strip[i], strip[i + 2]] : [strip[i], strip[i + 1], strip[i + 2]];
  if (p !== q && q !== r && p !== r) indices.push(p, q, r);
}
if (indices.some((x) => x >= NV)) throw new Error('index out of range');
const mn = [0, 1, 2].map((k) => Math.min(...positions.filter((_, i) => i % 3 === k))), mx = [0, 1, 2].map((k) => Math.max(...positions.filter((_, i) => i % 3 === k)));
fs.writeFileSync(outp, JSON.stringify({ source: inp.split(/[\/]/).pop(), vertices: NV, triangles: indices.length / 3, bounds: { min: mn, max: mx }, positions, normals, uv: uvs, indices }));
console.log(`${outp}: ${NV} vertices, ${indices.length / 3} triangles, bounds ${mn.map((x) => x.toFixed(4))} .. ${mx.map((x) => x.toFixed(4))}`);
