// XACT sound bank (XSB, Xbox 360 big-endian, formatVersion 43) parser.
// Usage: node tools/xsb.mjs <file.xsb>   -> JSON {bank, waveBanks, cues:[{name, waves:[{bank,wave}]}]}
import fs from 'node:fs';

export function parseXsb(buf) {
  if (buf.toString('latin1', 0, 4) !== 'KBDS') throw new Error('not a BE XSB');
  const u8 = (o) => buf[o], u16 = (o) => buf.readUInt16BE(o), u32 = (o) => buf.readUInt32BE(o);
  const version = u16(6);
  
  const nBanks = u8(0x1b), nSounds = u16(0x1c), nameTableLen = u16(0x20);
  const simpleOff = u32(0x22), complexOff = u32(0x26), namesOff = u32(0x2a);
  const bankNamesOff = u32(0x3a), soundsOff = u32(0x46);
  const name = buf.toString('latin1', 0x4a, 0x4a + 64).replace(/\0.*$/s, '');
  const waveBanks = [];
  for (let i = 0; i < nBanks; i++) waveBanks.push(buf.toString('latin1', bankNamesOff + i * 64, bankNamesOff + i * 64 + 64).replace(/\0.*$/s, ''));
  const names = buf.toString('latin1', namesOff, namesOff + nameTableLen).split('\0');
  if (names[names.length - 1] === '') names.pop();
  const nSimple = simpleOff === 0xffffffff ? 0 : (complexOff === 0xffffffff ? names.length : (complexOff - simpleOff) / 5), nComplex = names.length - nSimple;

  // sound at absolute offset -> list of {bank, wave}
  function sound(off) {
    const flags = u8(off);
    const complex = flags & 1;
    const len = u16(off + 7);
    // flags & 0x0e = the sound has an RPC list (MonoGame XactSound); every such sound in this game lists all 5 XGS curves (blob 00 17 05 + 5 curve offsets, AUDIO.md "Distance curves")
    const o = { flags, rpc: (flags & 0x0e) !== 0, category: u16(off + 1), volume: u8(off + 3), pitch: buf.readInt16BE(off + 4), priority: u8(off + 6), length: len, waves: [] };
    if (!complex) {
      o.waves.push({ wave: u16(off + 9), bank: u8(off + 11) });
    } else {
      const nClips = u8(off + 9);
      let p = off + 10;
      // clip: volume u8, filterFlags/unk u32 (skipped by walking), event data -- see docs/AUDIO.md
      const end = off + len;
      o.nClips = nClips;
      o.raw = buf.subarray(off, end).toString('hex');
      // heuristically scan clips: each clip = u8 vol, u32 offset(unused), u16 ... ; PlayWave event is type 1
      o.waves = scanComplex(buf, off, end, nClips);
      o.clips = parseClips(buf, off, nClips);
    }
    return o;
  }

  const cues = [];
  for (let i = 0; i < nSimple; i++) {
    const o = simpleOff + i * 5;
    cues.push({ index: i, kind: 'simple', flags: u8(o), sound: sound(u32(o + 1)) });
  }
  for (let i = 0; i < nComplex; i++) {
    const o = complexOff + i * 15;
    const flags = u8(o);
    const c = { index: nSimple + i, kind: 'complex', flags };
    if (flags & 4) c.sound = sound(u32(o + 1));
    else {
      // variation table (header u16 flags, u16 count, u32 unknown; flags>>3&7 = 1: entries {u32 soundOffset, u8 weightMin, u8 weightMax})
      c.variation = u32(o + 1);
      const vo = c.variation, vflags = u16(vo), vn = u16(vo + 2), vtype = (vflags >> 3) & 7;
      c.variations = [];
      if (vtype !== 1) throw new Error('unsupported variation table type ' + vtype);
      for (let k = 0; k < vn; k++) {
        const e = vo + 8 + k * 6;
        c.variations.push({ weightMin: u8(e + 4), weightMax: u8(e + 5), sound: sound(u32(e)) });
      }
      c.sound = { ...c.variations[0].sound, waves: c.variations.flatMap((v) => v.sound.waves) };
    }
    c.instanceLimit = u8(o + 9); c.fadeIn = u16(o + 10); c.fadeOut = u16(o + 12); c.instanceFlags = u8(o + 14);
    cues.push(c);
  }
  cues.forEach((c, i) => { c.name = names[i]; });
  return { version, name, waveBanks, nSounds, cues };
}

// Complex sounds: clip/event layout is not fully decoded. Every PlayWave event contains the byte
// signature ff 0c, then u16 wave index (big-endian), u8 wave-bank index. Verified against bank sizes
// (docs/AUDIO.md). Returns one entry per signature found.
function scanComplex(buf, off, end, nClips) {
  const waves = [];
  for (let p = off + 10; p + 5 <= end; p++) {
    if (buf[p] === 0xff && (buf[p + 1] === 0x0c || buf[p + 1] === 0x0d)) {
      waves.push({ wave: buf.readUInt16BE(p + 2), bank: buf[p + 4] });
      p += 4;
    }
  }
  return waves;
}

// Clip layout (sound offset + 10): per clip {u8 volume, u32 absolute clip offset, u16 filter freq?, u16 filter Q?} (9 bytes), preceded by
// the RPC/DSP blob. At the clip offset: u8 eventCount, events {u32 info (low 5 bits = type, rest timestamp), u16 randomOffset, payload}.
// type 1 (PlayWave): u8 0xff, u8 flags (0x0c; 0x0d on 4 of the looping cues, meaning open), u16 wave, u8 bank, u8 loop count (0xff = until stopped), u32 0.
// type 4 (PlayWave + variation): as type 1 then s16 pitchMin, s16 pitchMax(-100..100), then volume/filter ranges (unverified, kept raw).
function parseClips(buf, off, nClips) {
  const sndEnd = off + buf.readUInt16BE(off + 7);
  const clips = [];
  // clip headers sit right before the first clip offset target; locate by scanning for the known tail 5d c0 03 e8
  let p = off + 10;
  for (; p + 9 <= sndEnd; p++) if (buf.readUInt16BE(p + 5) === 0x5dc0 && buf.readUInt16BE(p + 7) === 0x03e8) break;
  for (let i = 0; i < nClips && p + 9 <= sndEnd; i++, p += 9) {
    const volume = buf[p], co = buf.readUInt32BE(p + 1);
    const nEv = buf[co]; let q = co + 1; const events = [];
    for (let k = 0; k < nEv; k++) {
      const info = buf.readUInt32BE(q), type = info & 0x1f, ts = info >>> 5, rnd = buf.readUInt16BE(q + 4);
      q += 6;
      if (type === 1 || type === 4) {
        const ev = { type, timestamp: ts, randomOffset: rnd, flags: buf[q + 1], wave: buf.readUInt16BE(q + 2), bank: buf[q + 4], loopCount: buf[q + 5] };
        q += 10;
        if (type === 4) { ev.pitchMin = buf.readInt16BE(q + 1); ev.pitchMax = buf.readInt16BE(q + 3); ev.rest = buf.subarray(q, q + 22).toString('hex'); q += 22; }
        events.push(ev);
      } else { events.push({ type, timestamp: ts, randomOffset: rnd }); break; }
    }
    clips.push({ volume, events });
  }
  return clips;
}

// XACT volume byte -> dB (MonoGame fit of the XACT table: 0xb4 = 0 dB, 0xff = +6, 0 = -96) and linear gain
export function xactDb(b) { return b === 0 ? -96 : ((-96 - 67.7385212334047) / (1 + Math.pow(b / 80.1748600297963, 0.432254984608615))) + 67.7385212334047; }

if (process.argv[1]?.endsWith('xsb.mjs') && process.argv[2]) {
  const x = parseXsb(fs.readFileSync(process.argv[2]));
  console.log(JSON.stringify(x, (k, v) => (k === 'raw' ? undefined : v), 1));
}
