import { nativeMail } from './templates.ts'

export function templatePatch(): Record<string, string | boolean> {
  const patch: Record<string, string | boolean> = {}
  for (const [name, mail] of Object.entries(nativeMail())) {
    patch['mailer_templates_' + name + '_content'] = mail.html
    patch['mailer_subjects_' + name] = mail.subject
    if (name.endsWith('_notification')) {
      patch['mailer_notifications_' + name.slice(0, -'_notification'.length) + '_enabled'] = true
    }
  }
  return patch
}

// Return only issue categories and keys owned by this module. Configuration
// responses can contain credentials and must never be sent to a log or file.
export function checkMail(value: unknown) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw Error('Unexpected Auth response')
  const cfg = value as Record<string, unknown>
  const discrepancies = Object.entries(templatePatch()).filter(([key, wanted]) => cfg[key] !== wanted)
  const issues: string[] = []
  if (cfg.mailer_autoconfirm !== false) issues.push('confirmation')
  if (cfg.mailer_otp_length !== 6 || cfg.mailer_otp_exp !== 600) issues.push('code')
  if (cfg.hook_send_email_enabled !== false) issues.push('hook')
  if (!/^email-smtp\.[a-z]{2}-[a-z]+-\d+\.amazonaws\.com$/.test(String(cfg.smtp_host)) ||
      !['465', '587'].includes(String(cfg.smtp_port))) issues.push('smtp')
  if (cfg.smtp_sender_name !== 'USKOČI' || !/^[^@\s]+@uskoci\.rs$/i.test(String(cfg.smtp_admin_email))) issues.push('sender')
  return { issues, templates: discrepancies.map(([key]) => key) }
}
