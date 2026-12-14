#!/usr/bin/env python3
"""Compose only three reviewed AI retention definitions over qualified795.

This segment is not a standalone migration. The final R10 builder owns one
common full preimage/postimage, source inventory and transactional admission.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
SHA = lambda value: hashlib.sha256(value).hexdigest()
MD5 = lambda value: hashlib.md5(value).hexdigest()
NATIVE_SHA = '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68'
BEFORE = {
    'private.guard_retention_ai_child': ('57c374edac340755d033506c92a5eec1', 'd2f25e0e86be29c714222a52f7855b455aa2aef199e4ad69eae68f507b3778b2'),
    'private.retention_ai_candidate': ('8de3062737dbb064e326d097fa6dc155', '076980f64c939c69fe7b02fd56b4d6693fdcd70a3c880867e91b3edbee280110'),
    'private.retention_ai_source_ready': ('23a5b8292ccf21bf94245916c0ef79f6', '7040414117d8dac5a8d50f483eda230ab15f0671a5dbc2039fded49267633373'),
}


def body(definition):
    parts = re.findall(r'AS \$function\$([\s\S]*?)\$function\$', definition)
    assert len(parts) == 1
    return parts[0]


def replace_once(source, old, new):
    assert source.count(old) == 1, old
    return source.replace(old, new)


def outputs():
    raw = (HERE / 'preimage.json').read_bytes()
    pre = json.loads(raw)
    assert pre['applicationSqlSha256'] == NATIVE_SHA
    assert (pre['routineCount'], pre['relationCount']) == (795, 170)
    assert {r['name'] for r in pre['routines']} == set(BEFORE)
    originals = {}
    for row in pre['routines']:
        assert (row['bodyMd5'], row['definitionSha256']) == BEFORE[row['name']]
        assert MD5(body(row['definition']).encode()) == row['bodyMd5']
        assert SHA(row['definition'].encode()) == row['definitionSha256']
        assert row['owner'] == 'postgres' and row['aclText'] == '{postgres=X/postgres}'
        originals[row['name']] = row['definition']
    changed = dict(originals)
    name = 'private.guard_retention_ai_child'
    changed[name] = replace_once(changed[name],
        "evidence:=cardinality(new.proposed_fact_ids)>0 or new.safety in('REVIEW','BLOCK');",
        "-- A classifier flag is timed security evidence, not a permanent business binding.\n"
        "     evidence:=cardinality(new.proposed_fact_ids)>0;")
    name = 'private.retention_ai_candidate'
    changed[name] = replace_once(changed[name],
        "or safety in('REVIEW','BLOCK')))",
        "or (safety in('REVIEW','BLOCK') and created_at+interval '7776000 seconds'>clock_timestamp())))")
    child_md5 = MD5(body(changed['private.guard_retention_ai_child']).encode())
    name = 'private.retention_ai_source_ready'
    old_child_md5 = BEFORE['private.guard_retention_ai_child'][0]
    assert changed[name].count(old_child_md5) == 3
    changed[name] = changed[name].replace(old_child_md5, child_md5)
    for definition in (originals[name], changed[name]):
        assert definition.count("private.closure_source_digest_v5()='b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c'") == 1
    definitions = ('-- SOURCE SEGMENT ONLY: qualified795 + three exact AI90d definitions.\n'
                   '-- No data, legal policy, source attestation, binding or readiness activation.\n\n'
                   + '\n'.join(changed[r['name']].rstrip() + ';\n' for r in pre['routines']))
    rollback = ('-- Source-only rollback; already deleted user content is not reconstructed.\n\n'
                + '\n'.join(originals[r['name']].rstrip() + ';\n' for r in pre['routines']))
    manifest = {
        'schemaVersion': 'USKOCI_AI_SECURITY_RETENTION_SOURCE_SEGMENT_V1',
        'status': 'SOURCE_CANDIDATE_NOT_APPLIED',
        'sourceCommit': pre['sourceCommit'], 'nativeRun': pre['qualifiedRun'],
        'applicationSql': pre['applicationSql'], 'applicationSqlSha256': NATIVE_SHA,
        'preimageSha256': SHA(raw), 'beforeFunctionCount': 795, 'afterFunctionCount': 795,
        'relationCount': 170, 'newRuntimeObjects': [],
        'authority': {
            'archive': 'docs/plan/proofs/legal-r53-source-20261213/USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip',
            'archiveSha256': 'e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c',
            'entry': 'legal/politika-privatnosti.html',
            'section': '6', 'ownerDecisions': ['O-09', 'O-10'],
            'securitySeconds': 7776000, 'existingAbandonmentSeconds': 2592000,
        },
        'changed': [dict(name=row['name'], signature=row['signature'],
                         identityArguments=row['identityArguments'],
                         beforeDefinitionSha256=row['definitionSha256'], beforeBodyMd5=row['bodyMd5'],
                         afterDefinitionSha256=SHA(changed[row['name']].encode()),
                         afterBodyMd5=MD5(body(changed[row['name']]).encode()),
                         owner=row['owner'], acl=row['aclText']) for row in pre['routines']],
        'dataMutation': False, 'historicalOriginReactivation': False,
        'policyWritten': False, 'bindingsWritten': False, 'readinessActivated': False,
        'sourceReadyFinalLiteralUnchanged': True,
        'integration': 'One common qualified795 R10 successor must compose this exact segment with legal-consent segment and full source inventory guards. No sequential standalone application.',
        'limits': [
            'Existing FALSE origins are intentionally not reinterpreted; past business linkage cannot be inferred from currently empty links.',
            'The existing volatile conversation executor deletes atomically after both deadlines; this is not a generic security-log cleanup.',
            'Actual account/conversation holds, business facts/proposals/commands/reviews/media, ownership and late-write fences remain unchanged.',
            'Native795 qualification is the preimage; this successor needs its own integrated native qualification before hosted use.',
        ],
        'files': {'definitions.sql': SHA(definitions.encode()), 'rollback-definitions.sql': SHA(rollback.encode())},
    }
    return {'definitions.sql': definitions, 'rollback-definitions.sql': rollback,
            'manifest.json': json.dumps(manifest, ensure_ascii=False, indent=2) + '\n'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    for name, content in outputs().items():
        target = HERE / name
        if args.check:
            assert target.read_bytes() == content.encode(), f'generated source drift: {name}'
        else:
            target.write_bytes(content.encode())
    print('AI90d three-definition source segment: ' + ('byte-exact' if args.check else 'built'))
