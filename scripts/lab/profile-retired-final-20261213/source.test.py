import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('profile_retired_build',HERE/'build.py')
build=importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


class Admission(unittest.TestCase):
    def test_unknown_transform_refused(self):
        for source in ('missing marker','anchor anchor'):
            with self.assertRaisesRegex(ValueError,'UNREVIEWED_TRANSFORM'):
                build.once(source,'anchor','replacement')

    def test_wrong_native_artifact_refused_before_output(self):
        original=(HERE/'manifest.json').read_bytes()
        pre=json.loads((HERE/'preimage.json').read_bytes())
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory)
            for path in pre['sources']:
                target=root/path;target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(b'unreviewed source\n')
            with self.assertRaisesRegex(ValueError,'NATIVE_ARTIFACT_DRIFT'):
                build.build(root)
        self.assertEqual((HERE/'manifest.json').read_bytes(),original)

    def test_raw_definition_and_manifest_pins(self):
        pre=json.loads((HERE/'preimage.json').read_bytes())
        for f in pre['functions']:
            self.assertEqual(build.md5(f['definition']),f['pinned_definition_md5'])
            self.assertEqual(build.md5(build.body(f['definition'])),f['body_md5'])
            self.assertEqual(len(build.body(f['definition'])),f['body_chars'])
        manifest=json.loads((HERE/'manifest.json').read_bytes())
        self.assertEqual(build.sha((HERE/'preimage.json').read_bytes()),manifest['preimageSha256'])
        for name,pin in manifest['files'].items():
            self.assertEqual(hashlib.sha256((HERE/name).read_bytes()).hexdigest(),pin,name)


if __name__=='__main__': unittest.main()
