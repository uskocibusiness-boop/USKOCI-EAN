#!/usr/bin/env python3
"""Offline, exact comparison of saved public HTML; never a legal activation.

Only the two observed Cloudflare email encodings and the exact saved optional
analytics script are normalized. Any other changed byte remains a difference.
The resulting comparison hash is NOT a legal_documents.sha256 source hash.
"""
from pathlib import Path
from html import unescape
from html.parser import HTMLParser
import hashlib
import json
import re

BASE = Path(__file__).resolve().parent
NAMES = ('uslovi-koriscenja', 'politika-privatnosti', 'brisanje-naloga', 'podrska')
BEACON = '''<script type="module" src="https://static.cloudflareinsights.com/beacon.min.js/vce701823e78c4301a35b7e07294d87301792088814092" integrity="sha512-UKNk8GbxkABxKcXYuLkO16EleLGUkcvJWtpSNmExE0Too3ZaFAxTscNWEc1OdAv5/BikHawapSCaiD2XCmp+Bw==" data-cf-beacon='{"version":"2024.11.0","token":"2f81b035ce5049118041513c1697e1b9","r":1,"spa":2}' crossorigin="anonymous"></script>\n'''
EMAIL = re.compile(r'^[^\s<>@?]+@[^\s<>@?]+\.[^\s<>@?]+(?:\?[^\r\n<>]*)?$')


def sha(data):
    return hashlib.sha256(data if isinstance(data, bytes) else data.encode()).hexdigest()


def decode_cf(value):
    if not re.fullmatch(r'(?:[0-9a-fA-F]{2}){2,}', value):
        raise ValueError('INVALID_OBSERVED_CF_HEX')
    data = bytes.fromhex(value)
    result = bytes(byte ^ data[0] for byte in data[1:]).decode('utf-8', errors='strict')
    if not EMAIL.fullmatch(result):
        raise ValueError('UNEXPECTED_OBSERVED_CF_TARGET')
    return result


def normalize(source):
    replacements = []

    def replace(match):
        decoded = decode_cf(match.group(2))
        replacements.append({'attribute': match.group(1), 'decodedTarget': unescape(decoded)})
        return match.group(1) + '00' + decoded.encode().hex() + match.group(3)

    result = re.sub(r'(data-cfemail=")([0-9a-fA-F]+)(")', replace, source)
    result = re.sub(r'(href="/cdn-cgi/l/email-protection#)([0-9a-fA-F]+)(")', replace, result)
    count = result.count(BEACON)
    if count not in (0, 1):
        raise ValueError('UNEXPECTED_ANALYTICS_FRAGMENT_COUNT')
    # No general script stripping, whitespace normalization or changing of text.
    return result, result.replace(BEACON, ''), replacements, count


class MainText(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.in_main = False
        self.skip_depth = 0
        self.cf_depth = 0
        self.parts = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'main':
            self.in_main = True
        if not self.in_main:
            return
        if self.skip_depth:
            self.skip_depth += 1
            return
        if tag in ('script', 'style'):
            self.skip_depth = 1
            return
        if self.cf_depth:
            self.cf_depth += 1
            return
        if '__cf_email__' in attrs.get('class', '').split():
            self.parts.append(decode_cf(attrs['data-cfemail']))
            self.cf_depth = 1
        if tag in ('p', 'h1', 'h2', 'h3', 'tr', 'li', 'details', 'div'):
            self.parts.append('\n')
        if tag in ('td', 'th'):
            self.parts.append(' | ')

    def handle_endtag(self, tag):
        if self.skip_depth:
            self.skip_depth -= 1
        elif self.cf_depth:
            self.cf_depth -= 1
        elif self.in_main and tag in ('p', 'h1', 'h2', 'h3', 'tr', 'li', 'details', 'div'):
            self.parts.append('\n')
        if tag == 'main':
            self.in_main = False

    def handle_data(self, data):
        if self.in_main and not self.skip_depth and not self.cf_depth:
            self.parts.append(data)

    def text(self):
        return '\n'.join(' '.join(line.split()) for line in ''.join(self.parts).splitlines() if line.strip()) + '\n'


def main():
    first_meta = json.loads((BASE / 'readback.json').read_text())
    repeat_meta = json.loads((BASE / 'repeat-read/readback.json').read_text())
    first_rows = first_meta.get('results', first_meta.get('documents', []))
    if not isinstance(first_rows, list):
        raise ValueError('FIRST_METADATA_SCHEMA_CHANGED')
    results = []
    for name in NAMES:
        first = (BASE / (name + '.html')).read_bytes()
        repeat = (BASE / 'repeat-read' / (name + '.html')).read_bytes()
        a = normalize(first.decode('utf-8', errors='strict'))
        b = normalize(repeat.decode('utf-8', errors='strict'))
        row_a = next(row for row in first_rows if row.get('name', row.get('document')) == name or row.get('url', '').endswith('/' + name))
        row_b = next(row for row in repeat_meta['results'] if row['name'] == name)
        if row_a['sha256'] != sha(first) or row_b['sha256'] != sha(repeat):
            raise ValueError('SAVED_CAPTURE_HASH_MISMATCH')
        if a[1] != b[1] or a[2] != b[2]:
            raise ValueError('PUBLIC_CONTENT_CHANGED_OUTSIDE_OBSERVED_TRANSFORMATIONS:' + name)
        text_a, text_b = MainText(), MainText()
        text_a.feed(first.decode())
        text_b.feed(repeat.decode())
        if text_a.text() != text_b.text():
            raise ValueError('PUBLIC_MAIN_TEXT_CHANGED:' + name)
        (BASE / (name + '-decoded-main.txt')).write_text(text_a.text())
        results.append({
            'document': name, 'url': row_b['url'],
            'first': {'sha256': sha(first), 'bytes': len(first), 'analyticsFragmentCount': a[3]},
            'repeat': {'sha256': sha(repeat), 'bytes': len(repeat), 'analyticsFragmentCount': b[3]},
            'rawBytesEqual': first == repeat,
            'emailOnlyNormalizedBytesEqual': a[0] == b[0],
            'allRemainingBytesEqual': a[1] == b[1],
            'comparativeNormalizedSha256': sha(a[1]),
            'decodedMainTextSha256': sha(text_a.text()),
            'cloudflareEmailAttributes': a[2],
            'visibleVersion': '1.0' if 'Verzija 1.0' in text_a.text() else None,
            'robots': re.findall(r'<meta\s+[^>]*name=["\']robots["\'][^>]*>', first.decode(), re.I),
            'visibleDraftMarker': bool(re.search(r'\b(nacrt|draft)\b', text_a.text(), re.I)),
        })
    report = {
        'schemaVersion': 'USKOCI_PUBLIC_LEGAL_CONTENT_COMPARISON_V1',
        'status': 'FOUR_SAVED_CAPTURES_EQUIVALENT_AFTER_EXACT_CLOUDFLARE_TRANSFORMATIONS',
        'observedDate': '2026-12-11',
        'scope': 'PUBLIC_READ_ONLY_CONTENT_COMPARISON_NOT_APPROVAL_OR_ACTIVATION',
        'repeatReadback': 'repeat-read/readback.json',
        'decoderReadback': 'cloudflare-decoder-readback.json',
        'decoderAlgorithm': 'First hex byte is XOR key; remaining bytes XOR key, decoded as UTF-8. Only data-cfemail and email-protection href fragments are normalized to key 00.',
        'exactOptionalAnalyticsFragment': {'bytes': len(BEACON.encode()), 'sha256': sha(BEACON)},
        'limitations': [
            'Comparison covers these saved responses, not future page changes.',
            'The comparison hash is not a source artifact hash suitable for automatic legal_documents activation.',
            'Analytics script presence differs; no reason for its conditional delivery is inferred.',
            'An HTTP 200 response and version label do not prove the provenance of approval or a database activation.',
        ],
        'documents': results,
    }
    (BASE / 'stability-readback.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print(json.dumps({'status': report['status'], 'documents': len(results), 'allRemainingBytesEqual': all(row['allRemainingBytesEqual'] for row in results)}, ensure_ascii=False))


if __name__ == '__main__':
    main()
