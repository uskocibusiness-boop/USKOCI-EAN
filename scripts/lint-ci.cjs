#!/usr/bin/env node
'use strict';
// WI-01: run ESLint exactly like .github/workflows/quality-audit.yml (pinned eslint@9.39.4 + eslint-config-expo@58.0.4,
// installed outside the project without touching package.json or the lockfile). Report only; no automatic fixes.
// Usage: npm run lint:ci [-- <paths...>]   (default: src)
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const PINS = ['eslint@9.39.4', 'eslint-config-expo@58.0.4'];
const tools = path.join(os.tmpdir(), 'uskoci-eslint-' + PINS.join('_').replace(/[^a-z0-9._-]/gi, '_'));
const eslintBin = path.join(tools, 'node_modules', 'eslint', 'bin', 'eslint.js');
if (!fs.existsSync(eslintBin)) {
  const npmCli = process.env.npm_execpath;
  const command = process.platform === 'win32' && npmCli && fs.existsSync(npmCli)
    ? [process.execPath, npmCli] : ['npm'];
  execFileSync(command[0], [...command.slice(1), 'install', '--prefix', tools, '--no-save', '--package-lock=false', '--no-audit', '--no-fund', ...PINS], { stdio: 'inherit' });
}
const targets = process.argv.slice(2).length ? process.argv.slice(2) : ['src'];
try {
  execFileSync(process.execPath, [eslintBin, ...targets], { stdio: 'inherit', cwd: path.join(__dirname, '..'),
    env: { ...process.env, NODE_PATH: path.join(tools, 'node_modules') } });
} catch (error) { process.exitCode = typeof error.status === 'number' ? error.status : 1; }
