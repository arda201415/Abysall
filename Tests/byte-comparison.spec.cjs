'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const test = require('node:test');
const { assertBytesEqual } = require('../Tools/assert-bytes-equal.cjs');
const size = 342087;

function deterministicBytes(length = size) {
  const bytes = Buffer.alloc(length);
  for (let index = 0; index < length; index += 1) {
    bytes[index] = (index * 31 + (index >>> 8)) & 255;
  }
  return bytes;
}

function rejectsBytes(actual, expected, detail) {
  assert.throws(() => assertBytesEqual(actual, expected, 'Synthetic bytes differ'), error => {
    assert.equal(error.code, 'ERR_ASSERTION');
    assert.equal(error.message, `Synthetic bytes differ (${detail})`);
    assert(error.message.length < 256, 'Diagnostic must stay bounded');
    assert.equal(error.actual, undefined, 'Assertion must not retain the input buffers');
    assert.equal(error.expected, undefined, 'Assertion must not retain the input buffers');
    return true;
  });
}

test('byte comparison accepts equal, empty and sliced buffers', () => {
  const bytes = deterministicBytes();
  assertBytesEqual(bytes, bytes, 'Same reference');
  assertBytesEqual(bytes, Buffer.from(bytes), 'Independent copies');
  assertBytesEqual(Buffer.alloc(0), Buffer.alloc(0), 'Empty buffers');
  const padded = Buffer.concat([Buffer.from([255]), bytes, Buffer.from([0])]);
  assertBytesEqual(padded.subarray(1, -1), bytes, 'Sliced buffer');
});

test('byte comparison rejects widespread corruption', () => {
  const bytes = deterministicBytes(), changed = Buffer.from(bytes);
  for (let index = 0; index < changed.length; index += 1) changed[index] ^= 255;
  rejectsBytes(changed, bytes, `lengths ${size}/${size}; first difference at byte 0`);
});

test('byte comparison rejects last-byte corruption after an equal prefix', () => {
  const bytes = deterministicBytes(), changed = Buffer.from(bytes);
  changed[changed.length - 1] ^= 1;
  rejectsBytes(changed, bytes, `lengths ${size}/${size}; first difference at byte ${size - 1}`);
});

test('byte comparison rejects shorter and longer buffers in either argument', () => {
  const bytes = deterministicBytes();
  for (const other of [bytes.subarray(0, -1), Buffer.concat([bytes, Buffer.from([0])])]) {
    const offset = Math.min(bytes.length, other.length);
    rejectsBytes(bytes, other, `lengths ${bytes.length}/${other.length}; first difference at byte ${offset}`);
    rejectsBytes(other, bytes, `lengths ${other.length}/${bytes.length}; first difference at byte ${offset}`);
  }
  rejectsBytes(Buffer.alloc(0), Buffer.from([0]), 'lengths 0/1; first difference at byte 0');
});

test('byte comparison requires Buffer values in both arguments', () => {
  const bytes = Buffer.from([0, 1, 127, 255]);
  for (const other of [new Uint8Array(bytes), [...bytes], bytes.toString('latin1'),
    null, undefined, { equals: () => true }]) {
    rejectsBytes(bytes, other, 'expected byte buffers');
    rejectsBytes(other, bytes, 'expected byte buffers');
  }
});

test('byte comparison bounds large mismatch failures under a constrained heap', () => {
  const env = { ...process.env };
  delete env.NODE_TEST_CONTEXT;
  const script = `
const assert = require('node:assert/strict');
const { assertBytesEqual } = require(${JSON.stringify(require.resolve('../Tools/assert-bytes-equal.cjs'))});
${deterministicBytes.toString()}
${rejectsBytes.toString()}
const size = 8 * 1024 * 1024;
const bytes = deterministicBytes(size), changed = Buffer.from(bytes);
for (let index = 0; index < size; index += 1) changed[index] ^= 255;
rejectsBytes(changed, bytes, 'lengths ' + size + '/' + size + '; first difference at byte 0');
bytes.copy(changed);
changed[size - 1] ^= 1;
rejectsBytes(changed, bytes, 'lengths ' + size + '/' + size + '; first difference at byte ' + (size - 1));
console.log('PASS constrained heap byte mismatches');
`;
  const result = spawnSync(process.execPath, ['--max-old-space-size=32', '--eval', script], {
    env, encoding: 'utf8', timeout: 15_000, maxBuffer: 64 * 1024,
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stdout + result.stderr);
  assert.match(result.stdout, /PASS constrained heap byte mismatches/);
});
