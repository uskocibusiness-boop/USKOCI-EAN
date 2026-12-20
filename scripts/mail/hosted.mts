import { checkMail, templatePatch } from './settings.ts'

// No disk writes. Check is the default. The caller must independently
// specify the target of a write as well as the client's deployed API URL.
async function run() {
  const [action = '--check', target, ...extra] = process.argv.slice(2)
  const ref = /^https:\/\/([a-z0-9]{20})\.supabase\.co$/.exec(process.env.USKOCI_API_URL ?? '')?.[1]
  const token = process.env.SUPABASE_ACCESS_TOKEN
  if (!ref || !token || extra.length ||
      !((action === '--check' && target === undefined) || (action === '--apply' && target === ref))) {
    throw Error('Expected a configured target and --check or --apply <project-ref>')
  }
  const call = async (write = false) => {
    const response = await fetch('https://api.supabase.com/v1/projects/' + ref + '/config/auth', {
      method: write ? 'PATCH' : 'GET',
      headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      body: write ? JSON.stringify(templatePatch()) : undefined,
      signal: AbortSignal.timeout(20_000), redirect: 'error',
    })
    if (!response.ok) throw Error('Management API returned ' + response.status)
    if (write) { await response.body?.cancel(); return }
    return checkMail(await response.json())
  }
  let report = await call()
  if (action === '--apply' && report && !report.issues.length && report.templates.length) {
    await call(true)
    report = await call()
  }
  if (!report) throw Error('Verification failed')
  console.log(JSON.stringify(report))
  if (report.issues.length || report.templates.length) process.exitCode = 1
}
run().catch(() => {
  console.error('Cannot verify Auth. Check project, permission, SMTP setup and network. Recheck before repeating a write.')
  process.exitCode = 2
})
