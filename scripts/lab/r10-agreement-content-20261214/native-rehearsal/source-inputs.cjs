'use strict';
// Exact existing review inputs. This module does not authorize a target or
// qualify PostgreSQL; it only binds the bounded catalog derivation to source.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const ROOT = path.resolve(__dirname, '../../../..');
const PACKAGE = 'scripts/lab/r10-agreement-content-20261214';
const REVIEW_SHA = '7832db9dacf55f85a59d7619a10b6b68723a8c81d466451725b49701b9d2aeca';
const SQL_SHA = 'f754f81f4fe84d7c9daa6e57f1695fd88892a60a923e283ff6938945dc067cfe';
const PROVENANCE_SHA = 'f7bc4c137883bad0dfb86f487844d08e4a3f4fcd20305d13fd924581a67f5703';
const ORDER = ['schema.sql', 'cancellation-clock.sql', 'new-functions.sql', 'integrations.sql', 'export.sql', 'grants.sql'];
const sha = raw => crypto.createHash('sha256').update(raw).digest('hex');
const gitBlob = raw => crypto.createHash('sha1').update('blob ' + Buffer.byteLength(raw) + '\0').update(raw).digest('hex');

function sourceInputs() {
  const raw = fs.readFileSync(path.join(ROOT, PACKAGE, 'review-input.json'));
  assert.equal(sha(raw), REVIEW_SHA, 'exact agreement review');
  const review = JSON.parse(raw);
  assert.equal(review.preimage.sourceSha, 'd093c99a04555ca22a532c7984c8885554993b80');
  assert.equal(review.preimage.nativeRunId, '49202158145');
  assert.equal(review.preimage.sqlSha256, SQL_SHA);
  assert.equal(review.preimage.provenanceSha256, PROVENANCE_SHA);
  const archive = path.join(ROOT, review.preimage.archivePath);
  assert.equal(sha(fs.readFileSync(path.join(archive, 'isolated-candidate-application.sql'))), SQL_SHA);
  const provenanceRaw = fs.readFileSync(path.join(archive, 'candidate-object-provenance.json'));
  assert.equal(sha(provenanceRaw), PROVENANCE_SHA);
  assert.deepEqual(Object.keys(review.sqlGitBlobs).sort(), [...ORDER].sort());
  const sources = Object.fromEntries(ORDER.map(name => {
    const bytes = fs.readFileSync(path.join(ROOT, PACKAGE, name));
    assert.equal(gitBlob(bytes), review.sqlGitBlobs[name], name + ' reviewed source');
    return [name, { sql: bytes.toString('utf8'), sha256: sha(bytes), gitBlob: gitBlob(bytes) }];
  }));
  return { review, provenance: JSON.parse(provenanceRaw), sources };
}

module.exports = { ROOT, PACKAGE, REVIEW_SHA, SQL_SHA, PROVENANCE_SHA, ORDER, sha, sourceInputs };
