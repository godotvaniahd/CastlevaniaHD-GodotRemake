// DDS (ARGB32 big-endian / DXT1/3/5 with 16-bit byteswap, linear) -> PNG.  node dds2png.mjs in.dds out.png [--swap16] [--level N]  (N = mip level, stored after level 0)
import fs from 'fs'; import zlib from 'zlib';
export function decodeDDS(b, swap = false, level = 0) {
  if (b.toString('ascii', 0, 4) !== 'DDS ') throw new Error('not DDS');
  let h = b.readUInt32LE(12), w = b.readUInt32LE(16); const mips = b.readUInt32LE(28), pf = b.readUInt32LE(0x50), fcc = b.toString('ascii', 0x54, 0x58);
  const bits = b.readUInt32LE(0x58); let d = b.subarray(128);
  
  if (pf & 4) { d = Buffer.from(d); d.swap16(); }
  if (level) {
    if (level >= mips) throw new Error(`no mip level ${level} (${mips} stored)`);
    for (let l = 0; l < level; l++) {
      d = d.subarray(pf & 4 ? Math.ceil(w / 4) * Math.ceil(h / 4) * (fcc === 'DXT1' ? 8 : 16) : w * h * bits / 8);
      w = Math.max(1, w >> 1); h = Math.max(1, h >> 1);
    }
  }
  const out = Buffer.alloc(w * h * 4);
  const c565 = v => [((v >> 11) & 31) * 255 / 31, ((v >> 5) & 63) * 255 / 63, (v & 31) * 255 / 31].map(Math.round);
  if (!(pf & 4)) { // uncompressed
    const bpp = bits / 8;
    for (let i = 0; i < w * h; i++) { if (bpp === 4) { out[i*4] = d[i*4+1]; out[i*4+1] = d[i*4+2]; out[i*4+2] = d[i*4+3]; out[i*4+3] = d[i*4]; } else if (bpp === 2) { const v = d.readUInt16BE(i*2), e5 = x => Math.round(x * 255 / 31); out[i*4] = e5((v >> 10) & 31); out[i*4+1] = e5((v >> 5) & 31); out[i*4+2] = e5(v & 31); out[i*4+3] = v & 0x8000 ? 255 : 0; } }
  } else {
    const bs = fcc === 'DXT1' ? 8 : 16; let p = 0;
    for (let by = 0; by < h; by += 4) for (let bx = 0; bx < w; bx += 4) {
      const cp = p + (bs === 8 ? 0 : 8), c0 = d.readUInt16LE(cp), c1 = d.readUInt16LE(cp + 2), idx = d.readUInt32LE(cp + 4);
      const a = c565(c0), c = c565(c1);
      const pal = [a, c]; let tr = false;
      if (c0 > c1 || bs === 16) { pal.push(a.map((x, k) => Math.round((2*x + c[k]) / 3)), a.map((x, k) => Math.round((x + 2*c[k]) / 3))); }
      else { pal.push(a.map((x, k) => Math.round((x + c[k]) / 2)), [0, 0, 0]); tr = true; }
      for (let j = 0; j < 16; j++) {
        const s = (idx >> (2*j)) & 3, X = bx + (j & 3), Y = by + (j >> 2); if (X >= w || Y >= h) continue;
        let al = 255;
        if (fcc === 'DXT3') al = ((d[p + (j >> 1)] >> ((j & 1) * 4)) & 15) * 17;
        else if (fcc === 'DXT5') { const a0 = d[p], a1 = d[p+1]; let bitsv = 0n; for (let k = 7; k >= 2; k--) bitsv = (bitsv << 8n) | BigInt(d[p+k]);
          const ai = Number((bitsv >> BigInt(3*j)) & 7n); al = ai === 0 ? a0 : ai === 1 ? a1 : a0 > a1 ? Math.round(((8-ai)*a0 + (ai-1)*a1)/7) : ai < 6 ? Math.round(((6-ai)*a0 + (ai-1)*a1)/5) : ai === 6 ? 0 : 255; }
        else if (tr && s === 3) al = 0;
        const o = (Y * w + X) * 4; out[o] = pal[s][0]; out[o+1] = pal[s][1]; out[o+2] = pal[s][2]; out[o+3] = al;
      }
      p += bs;
    }
  }
  return { w, h, rgba: out };
}
const crcT = [...Array(256).keys()].map(n => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xEDB88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const crc = b => { let c = ~0; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return ~c >>> 0; };
export function png({ w, h, rgba }) {
  const raw = Buffer.alloc((w * 4 + 1) * h); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w*4+1) + 1, y*w*4, (y+1)*w*4);
  const ch = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]), ch('IHDR', ih), ch('IDAT', zlib.deflateSync(raw)), ch('IEND', Buffer.alloc(0))]);
}
if (process.argv[1].endsWith('dds2png.mjs')) { const [i, o, ...f] = process.argv.slice(2); const l = f.indexOf('--level'); fs.writeFileSync(o, png(decodeDDS(fs.readFileSync(i), f.includes('--swap16'), l < 0 ? 0 : Number(f[l + 1])))); }
