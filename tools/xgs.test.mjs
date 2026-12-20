import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseXgs } from './xgs.mjs';

test('XGS category behavior excludes the low three flag bits', () => {
  const data = Buffer.alloc(0x60);
  data.write('FSGX');
  data.writeUInt16BE(1, 0x13);
  data.writeUInt32BE(0x48, 0x21);
  data.writeUInt32BE(0x52, 0x39);
  for (const flags of [0, 7, 32, 39]) {
    data[0x48 + 5] = flags;
    const [category] = parseXgs(data).categories;
    assert.equal(category.instanceBehavior, flags < 8 ? 0 : 4);
    assert.equal(category.instanceFlags, flags);
  }
});

