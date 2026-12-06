'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const test = require('node:test');
const runner = path.resolve(__dirname, '../Tools/test.cjs');
const luau = process.env.LUAU_BIN || 'luau';

function fixture(t) {
  const tempRoot = process.env.OPENCODE_TMPDIR || process.env.OPENCODE_TEMP_DIR
    || path.join(os.tmpdir(), 'opencode');
  fs.mkdirSync(tempRoot, { recursive: true });
  const temp = fs.mkdtempSync(path.join(tempRoot, 'abysall-test-runner-'));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const root = path.join(temp, 'repo');
  function write(relative, body) {
    const filename = path.join(root, relative);
    fs.mkdirSync(path.dirname(filename), { recursive: true });
    fs.writeFileSync(filename, body);
    return filename;
  }
  write('Tools/test.cjs', fs.readFileSync(runner));
  fs.mkdirSync(path.join(root, 'Tests'));
  function run(specs = [], executable = luau) {
    const result = spawnSync(process.execPath, [
      path.join(root, 'Tools/test.cjs'), '--luau', executable, ...specs,
    ], { cwd: temp, encoding: 'utf8', timeout: 60_000, maxBuffer: 4 * 1024 * 1024 });
    assert.ifError(result.error);
    return { ...result, output: result.stdout + result.stderr };
  }
  function tree() { return fs.readdirSync(root, { recursive: true }).sort(); }
  function modules() {
    write('Vendor/lib/entry.luau', 'return require("./nested/value")\n');
    write('Vendor/lib/nested/value.luau', 'return "nested value"\n');
  }
  return { root, temp, write, run, tree, modules };
}

test('runner keeps native specs in place and resolves nested relative requires', t => {
  const f = fixture(t);
  f.modules();
  f.write('Tests/native.spec.luau', `
assert(require("../Vendor/lib/entry") == "nested value")
assert(debug.info(1, "s"):match("native%.spec%.luau$"), "native spec must run in place")
print("PASS native nested require")
`);
  const before = f.tree();
  const result = f.run(['Tests/native.spec.luau']);
  assert.equal(result.status, 0, result.output);
  assert.match(result.output, /PASS native nested require/);
  assert.match(result.output, /1\/1 test files passed/);
  assert.deepEqual(f.tree(), before);
});

test('runner combines exact source injection with native and nested requires', t => {
  const f = fixture(t);
  f.modules();
  const text = '\n-- ]], ]=], ]==]\nreturn "embedded"\n';
  f.write('Sources/data.luau', '\uFEFF' + text);
  f.write('Tests/mixed.spec.luau', '\uFEFF' + `-- source: Sources/data.luau
-- source: Sources/data.luau
assert(source("Sources/data.luau") == ${JSON.stringify(text)})
assert(assert(loadstring(source("Sources/data.luau")))() == "embedded")
assert(require("../Vendor/lib/entry") == "nested value")
local ok, message = pcall(source, "missing")
assert(not ok and tostring(message):find("Undeclared source: missing", 1, true))
print("PASS mixed source and native require")
`);
  f.write('Tests/.abysall-test-unrelated.luau', 'unrelated preexisting file');
  const before = f.tree();
  const result = f.run(['Tests/mixed.spec.luau']);
  assert.equal(result.status, 0, result.output);
  assert.match(result.output, /PASS mixed source and native require/);
  assert.deepEqual(f.tree(), before);
  assert.equal(fs.readFileSync(path.join(f.root, 'Sources/data.luau'), 'utf8'), '\uFEFF' + text);
});

test('runner discovers all ten Luau specs by default, in sorted order', t => {
  const f = fixture(t);
  f.write('Sources/data.luau', 'injected');
  for (let index = 9; index >= 0; index -= 1) {
    f.write(`Tests/${index}.spec.luau`, index % 2 === 0
      ? `-- source: Sources/data.luau\nassert(source("Sources/data.luau") == "injected")\nprint("PASS discovered ${index}")\n`
      : `print("PASS discovered ${index}")\n`);
  }
  f.write('Tests/ignored.spec.cjs', 'throw new Error("must not execute")');
  f.write('Tests/helper.luau', 'error("must not execute")');
  f.write('Tests/.abysall-test-unrelated.luau', 'unrelated preexisting file');
  const before = f.tree();
  const result = f.run();
  assert.equal(result.status, 0, result.output);
  assert.match(result.output, /10\/10 test files passed/);
  assert.deepEqual([...result.output.matchAll(/PASS discovered (\d)/g)].map(match => Number(match[1])),
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
  assert.deepEqual(f.tree(), before);
});

test('runner propagates native and injected failures, continues and cleans only its wrappers', t => {
  const f = fixture(t);
  f.write('Sources/data.luau', 'injected');
  f.write('Tests/injected.spec.luau', '-- source: Sources/data.luau\nerror(source("Sources/data.luau") .. " failure")');
  f.write('Tests/native.spec.luau', 'error("native failure")');
  f.write('Tests/pass.spec.luau', 'print("PASS after failures")');
  f.write('Tests/.abysall-test-unrelated.luau', 'unrelated preexisting file');
  const before = f.tree();
  const result = f.run(['Tests/injected.spec.luau', 'Tests/native.spec.luau', 'Tests/pass.spec.luau']);
  assert.equal(result.status, 1, result.output);
  assert.match(result.output, /injected failure/);
  assert.match(result.output, /native failure/);
  assert.match(result.output, /PASS after failures/);
  assert.match(result.output, /1\/3 test files passed/);
  assert.deepEqual(f.tree(), before);
});

test('runner reports a missing Luau executable and cleans its injected wrapper', t => {
  const f = fixture(t);
  f.write('Sources/data.luau', 'injected');
  f.write('Tests/injected.spec.luau', '-- source: Sources/data.luau\nprint(source("Sources/data.luau"))');
  const before = f.tree();
  const result = f.run(['Tests/injected.spec.luau'], path.join(f.temp, 'missing-luau'));
  assert.equal(result.status, 1, result.output);
  assert.match(result.output, /Install the Luau CLI/);
  assert.match(result.output, /0\/1 test files passed/);
  assert.deepEqual(f.tree(), before);
});

test('runner confines spec and source paths to the repository', t => {
  const f = fixture(t);
  const outside = f.write('../outside.spec.luau', 'print("OUTSIDE EXECUTED")');
  f.write('Tests/source.spec.luau', '-- source: ../outside.spec.luau\nprint("OUTSIDE EXECUTED")');
  const before = f.tree();
  for (const spec of ['../outside.spec.luau', outside, 'Tests/source.spec.luau']) {
    const result = f.run([spec]);
    assert.equal(result.status, 1, result.output);
    assert.match(result.output, /Path must stay within the repository:/);
    assert.doesNotMatch(result.stdout, /OUTSIDE EXECUTED/);
  }
  assert.deepEqual(f.tree(), before);
});

test('runner also confines symlinked spec and source paths', t => {
  const f = fixture(t);
  f.write('../outside/spec.luau', 'print("OUTSIDE EXECUTED")');
  try {
    fs.symlinkSync(path.join(f.temp, 'outside'), path.join(f.root, 'linked'),
      process.platform === 'win32' ? 'junction' : 'dir');
  } catch (error) {
    if (!['EPERM', 'EACCES', 'ENOTSUP'].includes(error.code)) throw error;
    t.skip(`Directory symlinks unavailable: ${error.code}`);
    return;
  }
  f.write('Tests/source.spec.luau', '-- source: linked/spec.luau\nprint("OUTSIDE EXECUTED")');
  for (const spec of ['linked/spec.luau', 'Tests/source.spec.luau']) {
    const result = f.run([spec]);
    assert.equal(result.status, 1, result.output);
    assert.match(result.output, /Path must stay within the repository:/);
    assert.doesNotMatch(result.stdout, /OUTSIDE EXECUTED/);
  }
});
