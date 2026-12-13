"""Reproduce the exact committed generator admission, without DB or mutation."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import types

root = Path('/workspace/scratch/06877eab8578/worktrees/retention-native-integration')
source_sha = 'f0080fb4134f3b01f2c438fa80f3331cfd8aeeec'
relative = 'scripts/bootstrap/generate.py'
raw = subprocess.check_output(['git', 'show', source_sha + ':' + relative], cwd=root)
sys.path.insert(0, str(root / 'scripts/bootstrap'))
module = types.ModuleType('exact_committed_generator_under_probe')
module.__file__ = str(root / relative)
exec(compile(raw, source_sha + ':' + relative, 'exec'), module.__dict__)

module.admit_inventory_shape((771, 169, 159, 0), 'ISOLATED_NATIVE_REHEARSAL')
try:
    module.admit_inventory_shape((797, 170, 160, 0), 'ISOLATED_NATIVE_REHEARSAL')
except module.BootstrapError as error:
    assert str(error) == 'Unreviewed isolated WI70 inventory shape'
    proof = {'status': 'SOURCE_REPRODUCED_NOT_NATIVE_GENERATOR_DIAGNOSTIC',
        'sourceSha': source_sha, 'sourceFile': relative,
        'sourceFileSha256': hashlib.sha256(raw).hexdigest(),
        'scope': 'ISOLATED_NATIVE_REHEARSAL',
        'acceptedPriorShape': [771, 169, 159, 0],
        'rejectedRetentionShape': [797, 170, 160, 0],
        'exceptionType': type(error).__name__, 'message': str(error),
        'limitation': 'The native artifact retains the generic BootstrapError outcome and successful independent post-COMMIT full metadata parity. This exact detailed exception was reproduced from committed source; it was not present in the original native log.'}
    output = Path(__file__).with_suffix('.json')
    output.write_text(json.dumps(proof, indent=2) + '\n')
    print(json.dumps(proof, indent=2))
else:
    raise AssertionError('The committed source unexpectedly admitted the retention shape')
