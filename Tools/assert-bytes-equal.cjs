'use strict';

const assert = require('node:assert/strict');

function assertBytesEqual(actual, expected, message) {
  if (!Buffer.isBuffer(actual) || !Buffer.isBuffer(expected)) {
    assert.fail(`${message} (expected byte buffers)`);
  }
  if (actual.equals(expected)) return;
  // Avoid enormous deepEqual diffs while retaining an exact byte comparison.
  const limit = Math.min(actual.length, expected.length);
  let offset = 0;
  while (offset < limit && actual[offset] === expected[offset]) offset += 1;
  assert.fail(`${message} (lengths ${actual.length}/${expected.length}; first difference at byte ${offset})`);
}

module.exports = { assertBytesEqual };
