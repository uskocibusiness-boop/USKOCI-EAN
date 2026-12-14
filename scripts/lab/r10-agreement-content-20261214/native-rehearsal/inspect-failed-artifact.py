"""Read only the exact original failed native qualification artifact."""
import hashlib, io, json, os, re, stat, subprocess, urllib.error, urllib.parse, urllib.request, zipfile
from pathlib import Path, PurePosixPath

REPO = 'uskocibusiness-boop/USKOCI-EAN'
BRANCH = 'work/r10-agreement-content-20261214'
MARKER = 'Inspect native R10 agreement failure 20261214'
SOURCE = 'ba24de7a6581e795a3b26fe73c61c6664a641939'
RUN, JOB, ARTIFACT = 49235425944, 151469028267, 16726289124
SIZE = 176191
ZIP_SHA = 'c9240de92e5ae5cc8e05a253ba867cb30265aab95003d6159bf760736391fdc7'

def require(value, code):
    if not value:
        raise ValueError(code)

def digest(data):
    return hashlib.sha256(data).hexdigest()

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, newurl):
        return None

root = Path(os.environ['INSPECTION_ROOT'])
root.mkdir(parents=True, exist_ok=True)
opener = urllib.request.build_opener(NoRedirect())
headers = {'Authorization': 'Bearer ' + os.environ['GH_READ_TOKEN'],
           'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28',
           'User-Agent': 'USKOCI-native-failure-inspection'}

def api(suffix, filename):
    request = urllib.request.Request('https://api.github.com/repos/' + REPO + suffix, headers=headers)
    with opener.open(request, timeout=30) as response:
        require(response.status == 200, 'METADATA_STATUS')
        data = response.read()
    (root / filename).write_bytes(data)
    return json.loads(data)

def main():
    event = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_bytes())
    head = os.environ['GITHUB_SHA']
    require(re.fullmatch('[0-9a-f]{40}', head), 'HEAD')
    require(os.environ['GITHUB_REPOSITORY'] == event['repository']['full_name'] == REPO, 'REPOSITORY')
    require(os.environ['GITHUB_REF'] == event['ref'] == 'refs/heads/' + BRANCH, 'BRANCH')
    require(os.environ['GITHUB_EVENT_NAME'] == 'push' and event.get('deleted') is not True, 'EVENT')
    require(head == event['after'] == event['head_commit']['id'], 'EVENT_SHA')
    require(event['head_commit']['message'] == MARKER, 'MARKER')
    require(subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip() == head, 'CHECKOUT')
    run = api('/actions/runs/' + str(RUN), 'github-run.json')
    artifact = api('/actions/artifacts/' + str(ARTIFACT), 'github-artifact.json')
    jobs = api('/actions/runs/' + str(RUN) + '/jobs?per_page=100', 'github-jobs.json')
    require(run['id'] == RUN and run['head_sha'] == SOURCE and run['head_branch'] == BRANCH, 'RUN_SOURCE')
    require(run['workflow_id'] == 450437101 and run['event'] == 'push'
            and run['status'] == 'completed' and run['conclusion'] == 'failure', 'RUN_RESULT')
    job = [item for item in jobs['jobs'] if item['id'] == JOB]
    require(len(job) == 1 and job[0]['name'] == 'fresh-docker' and job[0]['conclusion'] == 'failure', 'JOB')
    steps = {item['name']: item for item in job[0]['steps']}
    require(steps['Destroy only this job\'s isolated local runtime']['conclusion'] == 'success', 'CLEANUP')
    require(artifact['id'] == ARTIFACT and artifact['workflow_run']['id'] == RUN
            and artifact['workflow_run']['head_sha'] == SOURCE, 'ARTIFACT_SOURCE')
    require(artifact['name'] == 'uskoci-fresh-qualification-' + SOURCE
            and artifact['expired'] is False and artifact['size_in_bytes'] == SIZE
            and artifact['digest'] == 'sha256:' + ZIP_SHA, 'ARTIFACT_IDENTITY')
    request = urllib.request.Request('https://api.github.com/repos/' + REPO
              + '/actions/artifacts/' + str(ARTIFACT) + '/zip', headers=headers)
    try:
        with opener.open(request, timeout=30):
            raise ValueError('EXPECTED_REDIRECT')
    except urllib.error.HTTPError as error:
        require(error.code == 302, 'REDIRECT_STATUS')
        location = error.headers.get('Location')
        error.close()
    parsed = urllib.parse.urlsplit(location or '')
    require(parsed.scheme == 'https' and bool(parsed.hostname)
            and not parsed.username and not parsed.password, 'REDIRECT_URL')
    with opener.open(urllib.request.Request(location, headers={'User-Agent':'USKOCI-native-failure-inspection'}), timeout=30) as response:
        require(response.status == 200, 'DOWNLOAD_STATUS')
        archive = response.read(SIZE + 1)
    require(len(archive) == SIZE and digest(archive) == ZIP_SHA, 'ORIGINAL_ZIP_BYTES')
    (root / ('original-run-' + str(RUN) + '.zip')).write_bytes(archive)
    selected = {'agreement-content-native-behavior-failure.json', 'agreement-content-native-behavior.tap',
                'agreement-content-native-behavior.json', 'outcome.json', 'cleanup.json',
                'database-transport.json', 'agreement-native-phases.json',
                'agreement-native-four-phase-failure.json', 'agreement-native-semantic-summary.json',
                'agreement-native-client-projections.tap', 'candidate-cohort-admission-failure.json', 'candidate-cohort-admission.json',
                'candidate-cohort-admission.log', 'candidate-post-commit-parity.json',
                'candidate-sql-rehearsal.json'}
    inventory, outputs = [], []
    with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
        infos = zipped.infolist()
        require(len({item.filename for item in infos}) == len(infos), 'DUPLICATE_PATH')
        files = [item for item in infos if not item.is_dir()]
        require(len(files) == 23 and sum(item.file_size for item in files) < 30000000, 'ORIGINAL_SIZE_BOUNDARY')
        for item in infos:
            name = item.filename
            p = PurePosixPath(name)
            require(not p.is_absolute() and '..' not in p.parts and '\\' not in name and '\x00' not in name, 'ZIP_PATH')
            require(not stat.S_ISLNK(item.external_attr >> 16), 'ZIP_SYMLINK')
            if item.is_dir():
                continue
            data = zipped.read(name)
            inventory.append({'path':name,'bytes':len(data),'sha256':digest(data)})
            if name in selected:
                text = data.decode('utf-8')
                require(os.environ['GH_READ_TOKEN'] not in text and re.search(
                    r'(?:github_pat_|gh[pousr]_|sb_secret_|sbp_|-----BEGIN [A-Z ]*PRIVATE KEY|\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)',text) is None,
                    'PUBLIC_DIAGNOSTIC_SECRET_SCAN')
                outputs.append((name, text))
                destination = root / 'original-proofs' / name
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(data)
    report = {'status':'ORIGINAL_NATIVE_FAILURE_INSPECTED_NOT_REQUALIFIED','sourceSha':SOURCE,
              'runId':RUN,'jobId':JOB,'artifactId':ARTIFACT,'zipBytes':SIZE,'zipSha256':ZIP_SHA,
              'members':inventory,'cleanup':'SUCCESS','hostedCalls':0,'nativeRerun':False}
    (root / 'inspection.json').write_text(json.dumps(report,indent=2)+'\n')
    print('ORIGINAL_NATIVE_FAILURE_INVENTORY ' + json.dumps(report,separators=(',',':')))
    for name, text in outputs:
        print('ORIGINAL_NATIVE_DIAGNOSTIC ' + json.dumps({'path':name,'characters':len(text),
              'displayTruncated':len(text)>40000,'content':text[:40000]},separators=(',',':')))

if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('NATIVE_ARTIFACT_INSPECTION_FAILED ' + (str(error) if isinstance(error,ValueError) else type(error).__name__))
        raise SystemExit(1) from None
