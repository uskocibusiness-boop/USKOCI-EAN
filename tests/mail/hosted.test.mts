import { test } from 'node:test'
import assert from 'node:assert/strict'
import { checkMail, templatePatch } from '../../scripts/mail/settings.ts'

const delivery = {
  mailer_autoconfirm: false, mailer_otp_length: 6, mailer_otp_exp: 600,
  hook_send_email_enabled: false, smtp_host: 'email-smtp.eu-north-1.amazonaws.com', smtp_port: '587',
  smtp_sender_name: 'USKOČI', smtp_admin_email: 'test@uskoci.rs',
}

test('auth patch owns exactly the eight templates, their subjects and the two security switches', () => {
  const fields = templatePatch()
  assert.equal(Object.keys(fields).length, 18)
  for (const key of Object.keys(fields)) assert.match(key, /^mailer_(templates_\w+_content|subjects_\w+|notifications_(password|email)_changed_enabled)$/)
  assert.equal(fields.mailer_notifications_password_changed_enabled, true)
  assert.equal(fields.mailer_notifications_email_changed_enabled, true)
  assert.deepEqual(checkMail({ ...delivery, ...fields }), { issues: [], templates: [] })
})

test('only issues and template keys leave the verifier, including on a malformed transport', () => {
  const report = checkMail({ ...delivery, ...templatePatch(), hook_send_email_enabled: true,
    mailer_otp_exp: 900, mailer_autoconfirm: true, smtp_host: 'email-smtp.eu-north-1.amazonaws.com.invalid',
    smtp_admin_email: 'secret@example.org', smtp_pass: 'do not log', mailer_templates_recovery_content: 'private' })
  assert.deepEqual(report, { issues: ['confirmation', 'code', 'hook', 'smtp', 'sender'],
    templates: ['mailer_templates_recovery_content'] })
  assert.throws(() => checkMail(null))
  assert.equal(checkMail({}).issues.length, 5)
})
