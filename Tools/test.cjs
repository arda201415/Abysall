#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const { spawnSync } = require('node:child_process');

const root = fs.realpathSync(path.resolve(__dirname, '..'));
const args = process.argv.slice(2);
let luau = process.env.LUAU_BIN || 'luau';
const specs = [];
for (let i = 0; i < args.length; i += 1) {
  if (args[i] === '--luau') {
    if (!args[i + 1]) throw new Error('--luau requires an executable path');
    luau = args[++i];
  } else {
    specs.push(args[i]);
  }
}
if (specs.length === 0) {
  specs.push(...fs.readdirSync(path.join(root, 'Tests'))
    .filter(name => name.endsWith('.spec.luau')).sort()
    .map(name => `Tests/${name}`));
}
if (specs.length === 0) throw new Error('No regression tests found');

function withinRoot(relative) {
  const resolved = path.resolve(root, relative);
  const outside = filename => {
    const rel = path.relative(root, filename);
    return rel === '..' || rel.startsWith(`..${path.sep}`) || path.isAbsolute(rel);
  };
  if (outside(resolved) || outside(fs.realpathSync(resolved))) {
    throw new Error(`Path must stay within the repository: ${relative}`);
  }
  return resolved;
}

function luaString(value) {
  let equals = '';
  while (value.includes(`]${equals}]`)) equals += '=';
  // A Lua long string drops an initial newline, so keep the source after a
  // sentinel byte and remove that byte at runtime.
  return `([${equals}[!${value}]${equals}]):sub(2)`;
}

let failed = 0;
for (const spec of specs) {
  let generatedFile;
  try {
    const specFile = withinRoot(spec);
    const body = fs.readFileSync(specFile, 'utf8').replace(/^\uFEFF/, '');
    const dependencies = [...body.matchAll(/^-- source: (.+)\r?$/gm)]
      .map(match => match[1].trim());
    const entries = [...new Set(dependencies)].map(relative => {
      const content = fs.readFileSync(withinRoot(relative), 'utf8').replace(/^\uFEFF/, '');
      return `[${luaString(relative)}] = ${luaString(content)}`;
    });
    // Native requires resolve from the executing file, not cwd. Run plain specs
    // in place; keep injected wrappers beside their spec so mixed/nested
    // requires work without copying the vendor archive or replacing require.
    let testFile = specFile;
    if (entries.length > 0) {
      const prelude = `local __sources = {\n${entries.join(',\n')}\n}\n`
        + 'local function source(name) return assert(__sources[name], "Undeclared source: " .. name) end\n';
      testFile = path.join(path.dirname(specFile), `.abysall-test-${randomUUID()}.luau`);
      const fd = fs.openSync(testFile, 'wx');
      generatedFile = testFile;
      try {
        fs.writeFileSync(fd, prelude + body);
      } finally {
        fs.closeSync(fd);
      }
    }
    process.stdout.write(`\n${spec}\n`);
    const result = spawnSync(luau, [testFile], {
      cwd: root, encoding: 'utf8', timeout: 60_000, maxBuffer: 4 * 1024 * 1024,
    });
    if (result.stdout) process.stdout.write(result.stdout);
    if (result.stderr) process.stderr.write(result.stderr);
    if (result.error) {
      process.stderr.write(`${result.error.message}\n`);
      if (result.error.code === 'ENOENT') {
        process.stderr.write('Install the Luau CLI, then use --luau PATH or set LUAU_BIN.\n');
      }
    }
    if (result.error || result.status !== 0) failed += 1;
  } finally {
    if (generatedFile) fs.rmSync(generatedFile, { force: true });
  }
}
process.stdout.write(`\n${specs.length - failed}/${specs.length} test files passed.\n`);
process.exitCode = failed ? 1 : 0;
