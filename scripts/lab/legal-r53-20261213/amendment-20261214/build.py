#!/usr/bin/env python3
"""Prepare only the three R53 files affected by the approved retention amendment.

No publication, legal-registry mutation or activation is performed. The original
archive and all unrelated standalone/embedded legal documents remain exact.
"""
from pathlib import Path
from html.parser import HTMLParser
import argparse
import hashlib
import json
import re
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ARCHIVE = ROOT / 'docs/plan/proofs/legal-r53-source-20261213/USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip'
ARCHIVE_SHA = 'e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c'
DECISION = 'Odobravam jednu godinu od otkazivanja, uz postojeća pravila za sporove'
TEXT = {
    'sr': (
        '1 godina od završetka.',
        '1 kalendarska godina od završetka ili otkazivanja Dogovora. '
        'Zajednički grupni sadržaj briše se kada je zadatak zatvoren i protekla je '
        'jedna kalendarska godina od poslednjeg završetka ili otkazivanja saradnje '
        'učesnika tog razgovora. Konkretno potrebni podaci za sporove ostaju '
        'zaštićeni postojećim pravilima i ograničenjem pristupa.'),
    'en': (
        '1 year from completion.',
        '1 calendar year from completion or cancellation of the Agreement. '
        'Shared group content is deleted when the task is closed and one calendar '
        'year has elapsed since the latest completion or cancellation of a '
        'collaboration involving a participant in that conversation. Data '
        'specifically necessary for disputes remain protected by the existing '
        'rules and access restrictions.'),
}


def sha(value):
    return hashlib.sha256(value if isinstance(value, bytes) else value.encode()).hexdigest()


def replace_once(value, old, new):
    if value.count(old) != 1:
        raise ValueError('EXACT_R53_FRAGMENT_REQUIRED: ' + old)
    return value.replace(old, new, 1)


def js_json(js, key):
    match = re.search(r'\b' + key + '=', js)
    if not match:
        raise ValueError('R53_EMBEDDED_DOCUMENTS_MISSING')
    return json.JSONDecoder().raw_decode(js[match.end():])[0]


class VisibleText(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []

    def handle_data(self, value):
        if value.strip():
            self.parts.append(value.strip())

    def text(self, value):
        self.feed(value)
        return '\n'.join(self.parts)


def prepare():
    if sha(ARCHIVE.read_bytes()) != ARCHIVE_SHA:
        raise ValueError('ORIGINAL_R53_ARCHIVE_CHANGED')
    with zipfile.ZipFile(ARCHIVE) as archive:
        original = {name: archive.read(name).decode('utf-8') for name in archive.namelist()
                    if name.endswith(('.html', '.js'))}
    outputs = {}
    js = original['assets/site.js']
    before_bodies = js_json(js, 'legalBodies')
    paths = js_json(js, 'legalPaths')
    if paths[1] != 'legal/politika-privatnosti.html':
        raise ValueError('PRIVACY_DOCUMENT_INDEX_CHANGED')
    for language, (old, new) in TEXT.items():
        path = paths[1].replace('.html', '.en.html') if language == 'en' else paths[1]
        html = replace_once(original[path], '<td>' + old + '</td>', '<td>' + new + '</td>')
        label = 'Verzija' if language == 'sr' else 'Version'
        html = replace_once(html, label + ' 1.0', label + ' 1.1')
        # The recovered stylesheet has one trailing blank. Normalize that
        # non-content byte in the new files; the source archive stays exact.
        outputs[path] = replace_once(html, '.practical .small{margin:0} \n', '.practical .small{margin:0}\n')
        js = replace_once(js, old, new)
    js = replace_once(js, "$('.warning').textContent=sr?'Verzija 1.0':'Version 1.0';",
                     "$('.warning').textContent=(sr?'Verzija ':'Version ')+(i===1?'1.1':'1.0');")
    outputs['assets/site.js'] = js
    after_bodies = js_json(js, 'legalBodies')
    if js_json(js, 'legalPaths') != paths or set(after_bodies) != {'sr', 'en'}:
        raise ValueError('LEGAL_NAVIGATION_CHANGED')
    matched = 0
    for language, bodies in after_bodies.items():
        if len(bodies) != len(before_bodies[language]) or len(bodies) != 8:
            raise ValueError('LEGAL_DOCUMENT_COUNT_CHANGED')
        for index, body in enumerate(bodies):
            expected = (replace_once(before_bodies[language][index], *TEXT[language])
                        if index == 1 else before_bodies[language][index])
            if body != expected:
                raise ValueError('UNRELATED_LEGAL_BODY_CHANGED')
            path = paths[index].replace('.html', '.en.html') if language == 'en' else paths[index]
            if VisibleText().text(body) not in VisibleText().text(outputs.get(path, original[path])):
                raise ValueError('INLINE_STANDALONE_MISMATCH: ' + path)
            matched += 1
    manifest = {
        'schemaVersion': 'USKOCI_R53_PRIVACY_OWNER_AMENDMENT_20261214',
        'status': 'PREPARED_NOT_PUBLISHED', 'ownerDecision': DECISION,
        'ownerDecisionDate': '2026-12-14', 'proposedPrivacyVersion': '1.1',
        'sourceArchive': ARCHIVE.relative_to(ROOT).as_posix(), 'sourceArchiveSha256': ARCHIVE_SHA,
        'scope': 'One calendar year after canonical completion/cancellation; group terminal gate and existing disputes',
        'files': {path: {'beforeSha256': sha(original[path]), 'afterSha256': sha(value),
                         'bytes': len(value.encode())} for path, value in sorted(outputs.items())},
        'checks': {'allEmbeddedBodiesMatchStandalone': matched, 'unrelatedEmbeddedBodiesUnchanged': 14,
                   'onlyPrivacyVersionBumped': True, 'originalArchiveUnchanged': True,
                   'standaloneCssTrailingBlanksRemoved': 2},
        'websitePublished': False, 'legalRegistryChanged': False,
        'historicalAcceptancesChanged': False, 'publicProductionActivated': False,
        'nextStep': 'Review current website source for concurrent changes, publish the three-file amendment, verify live bytes, then create the new immutable PRIVACY version and corresponding bindings through the existing legal contract before public release.',
    }
    return outputs, manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--out', type=Path, default=HERE / 'website')
    args = parser.parse_args()
    outputs, manifest = prepare()
    outputs = {args.out / path: value for path, value in outputs.items()}
    outputs[HERE / 'manifest.json'] = json.dumps(manifest, ensure_ascii=False, indent=2) + '\n'
    for path, value in outputs.items():
        if args.check:
            if not path.is_file() or path.read_bytes() != value.encode():
                raise ValueError('AMENDMENT_OUTPUT_DRIFT: ' + str(path))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(value, encoding='utf-8', newline='\n')
    print(json.dumps({'status': manifest['status'], 'modifiedWebsiteFiles': 3,
                      'embeddedParity': manifest['checks']['allEmbeddedBodiesMatchStandalone'],
                      'websitePublished': False}, ensure_ascii=False))


if __name__ == '__main__':
    main()
