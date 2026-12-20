import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

test('DLC music follows package number, then source record order', (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'dlc-songs-'));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const root = path.join(temp, 'packages');
  const output = path.join(temp, 'output');
  for (const [dir, nn, titles] of [['a', '07', ['B']], ['z', '02', ['Z', 'A']]]) {
    const sound = path.join(root, dir, 'data', 'sound');
    fs.mkdirSync(sound, { recursive: true });
    const data = Buffer.alloc(36 * titles.length);
    titles.forEach((title, i) => data.write(title, 36 * i + 4));
    fs.writeFileSync(path.join(sound, 'bgm' + nn + '_def.dat'), data);
  }
  execFileSync(process.execPath, [fileURLToPath(new URL('./decode_dlc_tables.mjs', import.meta.url)), root, output]);
  const { records } = JSON.parse(fs.readFileSync(path.join(output, 'bgm_dlc.json'), 'utf8'));
  assert.deepEqual(records.map(r => [r.package, r.cue]), [[2, 'Z'], [2, 'A'], [7, 'B']]);
});
