#!/usr/bin/env python3
"""Verify the recovered R53 source against its archive and saved HTTP evidence.

No network, database, publication, activation or application-file changes.
Only the exact observed Cloudflare transformations are reversed. The resulting
bytes must equal the original ZIP entry, including whitespace and all markup.
"""
from pathlib import Path, PurePosixPath
from html import escape, unescape
from html.parser import HTMLParser
import argparse
import hashlib
import importlib.util
import json
import re
import sys
import zipfile

# Importing the historical decoder must not write a bytecode cache into its
# archived proof directory. The default verifier is read-only.
sys.dont_write_bytecode = True

BASE = Path(__file__).resolve().parent
REPO = BASE.parents[3]
ARCHIVE = BASE / 'USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip'
ARCHIVE_SHA256 = 'e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c'
CAPTURES = BASE.parent / 'legal-publication-20261211'
NAMES = ('uslovi-koriscenja', 'politika-privatnosti', 'brisanje-naloga', 'podrska')
DECODER = '<script data-cfasync="false" src="/cdn-cgi/scripts/5c5dd728/cloudflare-static/email-decode.min.js"></script>'


def sha(data):
    return hashlib.sha256(data if isinstance(data, bytes) else data.encode()).hexdigest()


def load_historical_analyzer():
    # Its main() is guarded; importing only reuses the already-reviewed decoder,
    # the exact observed analytics fragment and the saved main-text extractor.
    spec = importlib.util.spec_from_file_location('observed_cf', CAPTURES / 'analyze-publication.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def reverse_observed_cf(source, observed):
    counts = {}
    value, counts['plainEmailAnchors'] = re.subn(
        r'<a href="/cdn-cgi/l/email-protection" class="__cf_email__" data-cfemail="([0-9a-fA-F]+)">\[email&#160;protected\]</a>',
        lambda match: escape(observed.decode_cf(match[1]), quote=False), source)
    value, counts['linkedEmailSpans'] = re.subn(
        r'<span class="__cf_email__" data-cfemail="([0-9a-fA-F]+)">\[email&#160;protected\]</span>',
        lambda match: escape(observed.decode_cf(match[1]), quote=False), value)
    value, counts['mailtoAttributes'] = re.subn(
        r'href="/cdn-cgi/l/email-protection#([0-9a-fA-F]+)"',
        lambda match: 'href="mailto:' + escape(unescape(observed.decode_cf(match[1])), quote=True) + '"', value)
    # An encoded original href can already contain &amp;. Decode that entity
    # exactly once before re-escaping its attribute, preserving the source form.
    counts['exactDecoderScripts'] = value.count(DECODER)
    counts['exactAnalyticsFragments'] = value.count(observed.BEACON)
    if counts['exactDecoderScripts'] != 1 or counts['exactAnalyticsFragments'] not in (0, 1):
        raise ValueError('UNEXPECTED_CLOUDFLARE_FRAGMENT_COUNT')
    return value.replace(DECODER, '').replace(observed.BEACON, ''), counts


class VisibleText(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts, self.skip = [], 0

    def handle_starttag(self, tag, attrs):
        if tag in ('script', 'style'):
            self.skip += 1

    def handle_endtag(self, tag):
        if tag in ('script', 'style'):
            self.skip = max(0, self.skip - 1)

    def handle_data(self, data):
        if not self.skip and data.strip():
            self.parts.append(data.strip())

    def text(self, value):
        self.feed(value)
        return '\n'.join(self.parts)


def verify():
    archive = ARCHIVE.read_bytes()
    if sha(archive) != ARCHIVE_SHA256:
        raise ValueError('ORIGINAL_R53_ARCHIVE_HASH_MISMATCH')
    manifest = json.loads((BASE / 'manifest.json').read_text())
    with zipfile.ZipFile(ARCHIVE) as zf:
        names = zf.namelist()
        if len(names) != len(set(names)) or len(names) != 56:
            raise ValueError('UNEXPECTED_ARCHIVE_INVENTORY')
        if set(names) != set(item['path'] for item in manifest['files']):
            raise ValueError('MANIFEST_PATH_MISMATCH')
        files = {}
        for info in zf.infolist():
            name = PurePosixPath(info.filename)
            if name.is_absolute() or '..' in name.parts or (info.external_attr >> 16) & 0o170000 == 0o120000:
                raise ValueError('UNSAFE_ARCHIVE_ENTRY')
            files[info.filename] = zf.read(info)
        for item in manifest['files']:
            data = files[item['path']]
            if len(data) != item['bytes'] or sha(data) != item['sha256']:
                raise ValueError('MANIFEST_CONTENT_MISMATCH:' + item['path'])

    observed = load_historical_analyzer()
    captures = []
    documents = []
    for name in NAMES:
        path = 'legal/' + name + '.html'
        canonical = files[path]
        canonical_text = observed.MainText()
        canonical_text.feed(canonical.decode('utf-8'))
        previous = REPO / 'docs' / path
        documents.append({
            'archivePath': path, 'bytes': len(canonical), 'contentSha256': sha(canonical),
            'publicUrl': 'https://uskoci.rs/legal/' + name,
            'priorRepositoryPath': previous.relative_to(REPO).as_posix(),
            'priorRepositorySha256': sha(previous.read_bytes()),
            'sameAsPriorRepositoryBytes': canonical == previous.read_bytes(),
            'decodedMainTextSha256': sha(canonical_text.text()),
        })
        for prefix in ('', 'repeat-read/'):
            capture_path = CAPTURES / (prefix + name + '.html')
            raw = capture_path.read_bytes()
            restored, transforms = reverse_observed_cf(raw.decode('utf-8'), observed)
            main = observed.MainText()
            main.feed(raw.decode('utf-8'))
            if restored.encode() != canonical or main.text() != canonical_text.text():
                raise ValueError('R53_CAPTURE_MISMATCH:' + prefix + name)
            # No broad script stripping or text normalization may hide new data.
            negative, _ = reverse_observed_cf(raw.decode('utf-8') + '<!-- unexpected-change -->', observed)
            if negative.encode() == canonical:
                raise ValueError('UNEXPECTED_CONTENT_CHANGE_WAS_IGNORED')
            captures.append({
                'capturePath': capture_path.relative_to(REPO).as_posix(),
                'captureSha256': sha(raw), 'canonicalArchivePath': path,
                'sourceBytesEqualAfterExactTransformations': True,
                'decodedMainTextEqual': True, 'unexpectedContentChangeRejected': True,
                'transformCounts': transforms,
            })

    js = files['assets/site.js'].decode('utf-8')
    def js_json(name):
        start = re.search(r'\b' + name + '=', js)
        return json.JSONDecoder().raw_decode(js[start.end():])[0]
    bodies, paths = js_json('legalBodies'), js_json('legalPaths')
    inline = []
    for language, entries in bodies.items():
        for index, body in enumerate(entries):
            path = paths[index].replace('.html', '.en.html') if language == 'en' else paths[index]
            body_text = VisibleText().text(body)
            if body_text not in VisibleText().text(files[path].decode('utf-8')):
                raise ValueError('INLINE_LEGAL_BODY_DIFFERS:' + path)
            inline.append({'archivePath': path, 'language': language, 'inlineBodyMatchesStandaloneText': True})

    return {
        'schemaVersion': 'USKOCI_R53_CANONICAL_SOURCE_RECOVERY_V1',
        'observedDate': '2026-12-13',
        'status': 'ORIGINAL_R53_RECOVERED_EIGHT_SAVED_CAPTURES_EXACTLY_RECONCILED',
        'archive': {'path': ARCHIVE.name, 'bytes': len(archive), 'sha256': sha(archive),
                    'files': len(files), 'expandedBytes': sum(len(value) for value in files.values())},
        'manifestVerified': True, 'documents': documents, 'savedCaptures': captures,
        'inlineLegalBodies': inline,
        'approvalBoundary': 'Preserve earlier O-09/O-10 and the recorded 7 December R53 website acceptance; source recovery is not a new professional legal opinion or runtime activation.',
        'limitations': [
            'Saved HTTP evidence is from 11 December; no new live website read is claimed.',
            'Only four Serbian documents have saved HTTP captures; other source files are archive/hash verified.',
            'Source contentSha256 values come from original ZIP entry bytes, not from a normalized HTTP hash.',
            'The Terms tie applicability to public launch; no calendar activation date is invented.',
            'No database, processor map, policy, readiness literal, website or public production state is changed.',
        ],
    }


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--write-report', action='store_true')
    args = parser.parse_args()
    report = verify()
    if args.write_report:
        (BASE / 'source-recovery.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print(json.dumps({'status': report['status'], 'archiveFiles': report['archive']['files'],
                      'exactCaptureMatches': len(report['savedCaptures']),
                      'inlineLegalBodyMatches': len(report['inlineLegalBodies'])}, ensure_ascii=False))
