#!/usr/bin/env python3
"""Obnovi samo deterministički class DML iz sačuvanog generatora, bez DB veze.

Puni raniji capture nije obnovljen. AST prefiks koji proizvodi četiri reference
SQL-a zavisi samo od 15 potvrđenih tehničkih opisa. Njegov rezultat mora tačno
odgovarati SHA-256 vrednostima forward/rollback fajlova sačuvanim pre gubitka diska.
Nije nova kvalifikacija, preflight niti aktivacija.
"""
import ast
import hashlib
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
RECOVERED = HERE / 'recovered-files'
TARGET = RECOVERED / 'scripts/lab/final-runtime-20261211/activation'
GENERATOR = TARGET / 'build.py'
EXPECTED = {
    'reference-forward.sql': 'b8e65cc02c9b36d1b8cd4a9e48f0f81a30868706673e38a0a3476dd0f9cdd704',
    'reference-rollback.sql': 'c698b6655b0ebf5fae8a8eac9e107b98524a805dcb288afc8a9136f93af4f3f1',
}

source = GENERATOR.read_text()
tree = ast.parse(source)
function = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == 'build')
globals_before_build = tree.body[:tree.body.index(function)]
namespace = {'__file__': str(GENERATOR)}
exec(compile(ast.Module(body=globals_before_build, type_ignores=[]), str(GENERATOR), 'exec'), namespace)
candidate = json.loads((RECOVERED / 'legal-internal/retention-policy-candidate-20261130.json').read_text())
namespace['rules'] = candidate['rules']

def assigned(node, name):
    return isinstance(node, ast.Assign) and any(isinstance(target, ast.Name) and target.id == name for target in node.targets)

start = next(index for index, node in enumerate(function.body) if assigned(node, 'classes'))
end = next(index for index, node in enumerate(function.body) if assigned(node, 'files'))
prefix = function.body[start:end + 1]
exec(compile(ast.Module(body=prefix, type_ignores=[]), str(GENERATOR), 'exec'), namespace)
files = namespace['files']
assert set(files) == {'reference-forward.sql', 'reference-rollback.sql', 'reference-preflight.sql', 'reference-readback.sql'}
records = []
for name, content in files.items():
    digest = hashlib.sha256(content.encode()).hexdigest()
    if name in EXPECTED:
        assert digest == EXPECTED[name], (name, digest, EXPECTED[name])
    (TARGET / name).write_text(content)
    records.append({'path': str((TARGET / name).relative_to(HERE)), 'sha256': digest,
                    'originalPreLossHashMatched': name in EXPECTED})
proof = {
    'schemaVersion': 'USKOCI_R53_REFERENCE_SOURCE_RECOVERY_V1',
    'status': 'INACTIVE_SOURCE_RECOVERY_ONLY',
    'generatorSha256': hashlib.sha256(source.encode()).hexdigest(),
    'candidateSha256': hashlib.sha256((RECOVERED / 'legal-internal/retention-policy-candidate-20261130.json').read_bytes()).hexdigest(),
    'databaseContacted': False, 'testsRerun': False, 'policyOrSourceBindingActivated': False,
    'files': records,
    'boundary': 'Forward i rollback byte-identični ranijim sačuvanim SHA-256 vrednostima. Preflight/readback izvedeni iz istog sačuvanog AST prefiksa; nema tvrdnje o novom hosted rezultatu.',
}
(HERE / 'reference-source-recovery.json').write_text(json.dumps(proof, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(proof, ensure_ascii=False))
