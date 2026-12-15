#!/usr/bin/env node
'use strict';
// Static audit outside the app bundle: pinned tools are installed in the OS temp directory, never in package.json,
// so production APK/AAB contents do not change. Findings are candidates; every deletion still needs proof (AGENTS.md).
// Usage: node scripts/audit-static.cjs [knip|jscpd|madge|all]
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const PINS = ['knip@6.56.0', 'jscpd@5.4.3', 'madge@8.0.0', 'typescript@5.9.3'];
const tools = path.join(os.tmpdir(), 'uskoci-audit-' + PINS.join('_').replace(/[^a-z0-9._-]/gi, '_'));
const bin = (name) => path.join(tools, 'node_modules', '.bin', name);
if (!fs.existsSync(bin('knip'))) {
  execFileSync('npm', ['install', '--prefix', tools, '--no-save', '--package-lock=false', '--no-audit', '--no-fund', ...PINS], { stdio: 'inherit' });
}
const root = path.join(__dirname, '..');
const run = (cmd, args) => {
  try { execFileSync(bin(cmd), args, { stdio: 'inherit', cwd: root }); } catch (error) { process.exitCode = typeof error.status === 'number' ? error.status : 1; }
};
const which = process.argv[2] || 'all';
if (which === 'knip' || which === 'all') run('knip', ['--no-progress', '--reporter', 'compact']);
if (which === 'jscpd' || which === 'all') run('jscpd', ['src', 'supabase/functions', '--min-lines', '12', '--reporters', 'console', '--silent', '--ignore', '**/*.test.*']);
if (which === 'madge' || which === 'all') run('madge', ['--circular', '--extensions', 'ts,tsx', '--ts-config', 'tsconfig.json', 'src']);
