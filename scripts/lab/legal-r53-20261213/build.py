#!/usr/bin/env python3
"""Generate the authorized isolated-LAB R53 publication package, without connecting to a database."""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import re
import sys
import uuid

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PROOF = ROOT / 'docs/plan/proofs/legal-r53-source-20261213'
SOURCE = ROOT / 'scripts/lab/fresh-install-20261211/source/current-application.sql'
EXPECTED_ARCHIVE = 'e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c'
KINDS = {'legal/uslovi-koriscenja.html': 'TERMS',
         'legal/politika-privatnosti.html': 'PRIVACY'}
LAB_VERSION = '1.0-R53-LAB'
ROUTINES = {
    'public.rpc_get_legal_bundle()': ('s', 'plpgsql', ['postgres', 'anon', 'authenticated', 'service_role']),
    'public.rpc_accept_legal_bundle(text)': ('v', 'plpgsql', ['postgres', 'authenticated', 'service_role']),
    'public.rpc_accept_reviewed_legal_bundle(text,text,text)': ('v', 'plpgsql', ['postgres', 'authenticated', 'service_role']),
    'private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)': ('v', 'sql', ['postgres']),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def dump(value):
    return json.dumps(value, ensure_ascii=False, indent=2) + '\n'


def source_recovery():
    spec = importlib.util.spec_from_file_location('r53_source', PROOF / 'verify_source.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.verify()


def lab_outputs(documents, source):
    routines = []
    for signature, (volatility, language, roles) in sorted(ROUTINES.items()):
        name = signature.split('(')[0]
        match = re.search(r'CREATE OR REPLACE FUNCTION ' + re.escape(name)
                          + r'\([^\n]*\)[\s\S]*?AS \$function\$([\s\S]*?)\$function\$;', source)
        if match is None:
            raise ValueError('R53_LAB_ROUTINE_SOURCE_MISSING:' + signature)
        routines.append({'signature': signature,
                         'bodyMd5': hashlib.md5(match[1].encode()).hexdigest(),
                         'owner': 'postgres', 'securityDefiner': True, 'strict': False,
                         'volatility': volatility, 'language': language,
                         'config': ['search_path=pg_catalog'],
                         'acl': sorted(role + '=X/postgres' for role in roles)})
    docs = []
    for item in documents:
        if item['runtimeDocumentKind']:
            kind = item['runtimeDocumentKind']
            identity = 'uskoci:fvyqqudqvizjrxaflhex:R53:' + kind + ':' + item['contentSha256']
            docs.append({'id': str(uuid.uuid5(uuid.NAMESPACE_URL, identity)),
                         'documentKind': kind, 'sourceVersion': '1.0',
                         'versionLabel': LAB_VERSION, 'contentSha256': item['contentSha256'],
                         'publicUrl': item['publicUrl'], 'archivePath': item['archivePath']})
    payload = {'archiveSha256': EXPECTED_ARCHIVE, 'projectRef': 'fvyqqudqvizjrxaflhex',
               'labVersion': LAB_VERSION, 'documents': docs, 'routines': routines}
    serial = '$r53_lab_payload$' + json.dumps(payload, ensure_ascii=False, separators=(',', ':')) + '$r53_lab_payload$::jsonb'
    guard = (HERE / 'lab-guard.sql.in').read_text()
    output = {}
    for action in ('publish', 'rollback'):
        output['lab-' + action + '.sql'] = (HERE / ('lab-' + action + '.sql.in')).read_text().replace(
            '__R53_LAB_PAYLOAD__', serial).replace('__R53_LAB_GUARD__', guard).replace(
                '__R53_LAB_LOCK_MODE__', 'SHARE ROW EXCLUSIVE' if action == 'publish' else 'ACCESS EXCLUSIVE')
    metadata = {
        'schemaVersion': 'USKOCI_R53_AUTHORIZED_LAB_PUBLICATION_V1',
        'status': 'PREPARED_NOT_APPLIED', 'targetProjectRef': payload['projectRef'],
        'authority': 'Existing owner authorization for a functional isolated LAB with owner test accounts',
        'sourceArchiveSha256': EXPECTED_ARCHIVE, 'documents': docs,
        'referenceDocuments': [x for x in documents if x['runtimeDocumentKind'] is None],
        'sourceRecoveryProof': (PROOF / 'source-recovery.json').relative_to(ROOT).as_posix(),
        'sourceRecoveryReportSha256': sha((PROOF / 'source-recovery.json').read_bytes()),
        'approvalContinuity': 'scripts/lab/final-runtime-20261211/legal-approval-continuity.json',
        'sourceSqlPath': SOURCE.relative_to(ROOT).as_posix(),
        'sourceSqlSha256': sha(SOURCE.read_bytes()), 'routinePreimage': routines,
        'timestampSemantics': {
            'source': 'One actual clock_timestamp() captured inside the successful LAB publication transaction',
            'publishedAtEqualsEffectiveAt': True,
            'meaning': 'Availability/activation of this exact version in this isolated LAB API',
            'historicalWebsiteFirstPublicationClaim': False,
            'globalPublicProdCommencementClaim': False,
            'precomputedTimestamp': None,
        },
        'firstApplicationPreimage': {'legalDocumentCount': 0, 'acceptanceCount': 0,
                                     'retentionPolicySetCount': 0, 'processorMapSetCount': 0},
        'idempotentReplay': 'Only the exact already-published LAB pair; existing timestamps and rows remain unchanged',
        'rollback': 'Only the exact pair before any account acceptance, with no policy or processor publication; removes no acceptance rows',
        'guardedWriteScope': ['Insert the two exact active LAB document rows', 'Rollback may delete only that exact pair before acceptance'],
        'unchanged': ['R53 content', 'existing registry and APIs', 'acceptance logic and ACL',
                      'R10 source/privacy/processor/retention attestations', 'DEV', 'public PROD', 'website'],
        'publicProdLaunchDateRequiredForThisLabEvent': False,
        'newContentApprovalRequired': False, 'hostedApplied': False,
    }
    output['lab-publication-metadata.json'] = dump(metadata)
    return output


def prepare():
    recovered = source_recovery()
    if recovered['archive']['sha256'] != EXPECTED_ARCHIVE:
        raise ValueError('R53_ARCHIVE_UNEXPECTED')
    if recovered != json.loads((PROOF / 'source-recovery.json').read_text()):
        raise ValueError('R53_SOURCE_RECOVERY_REPORT_DRIFT')
    source = SOURCE.read_text()
    documents = [{'archivePath': x['archivePath'], 'bytes': x['bytes'],
                  'contentSha256': x['contentSha256'], 'publicUrl': x['publicUrl'],
                  'runtimeDocumentKind': KINDS.get(x['archivePath'])}
                 for x in recovered['documents']]
    return lab_outputs(documents, source)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--out', type=Path, default=HERE,
                        help='Review artifact directory, not a database connection')
    args = parser.parse_args()
    outputs = prepare()
    manifest = {
        'schemaVersion': 'USKOCI_R53_PUBLICATION_CANDIDATE_MANIFEST_V1',
        'sourceOnly': True, 'applied': False,
        'authorizedLabPublishCandidate': True,
        'files': {name: {'bytes': len(value.encode()), 'sha256': sha(value.encode())}
                  for name, value in sorted(outputs.items())},
        'generatorSha256': sha(Path(__file__).read_bytes()),
        'preflightSha256': sha((HERE / 'preflight.sql').read_bytes()),
        'labTemplateSha256': {name: sha((HERE / name).read_bytes()) for name in
                             ('lab-guard.sql.in', 'lab-publish.sql.in', 'lab-rollback.sql.in',
                              'lab-readback.sql', 'r10-readback.sql')},
    }
    outputs['manifest.json'] = dump(manifest)
    if args.check:
        for name, value in outputs.items():
            if not (args.out / name).is_file() or (args.out / name).read_bytes() != value.encode():
                raise ValueError('R53_GENERATED_ARTIFACT_DRIFT:' + name)
    else:
        args.out.mkdir(parents=True, exist_ok=True)
        for name, value in outputs.items():
            (args.out / name).write_text(value)
    metadata = json.loads(outputs['lab-publication-metadata.json'])
    print(json.dumps({'status': metadata['status'], 'mode': 'CHECK' if args.check else 'GENERATE',
                      'runtimeDocuments': 2, 'referenceDocuments': 2,
                      'hostedApplied': False, 'databaseConnected': False}))


if __name__ == '__main__':
    main()
