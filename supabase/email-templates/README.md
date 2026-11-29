# USKOČI Auth email templates — DEV deployment

The 13 HTML files and `manifest.json` contain exactly 13 subjects and 13 bodies from the supplied draft package, adapted to the current app's original branding. They do not change Auth providers, redirects, SMTP, rate limits or notification enable flags. Security notifications remain in their existing enabled/disabled state.

The header at `assets/brand/email/uskoci-auth-header.png` is composed from the unchanged `assets/brand/premium-entry/logo.png` (approved Figma asset, SHA-256 `870f2b26838a06a3f0f6c92c9fc61ddc238b777be53562bdf8fb0a14da44cb86`) and the app's `assets/generated/uskoci-rounded.ttf`. Rebuild with `python scripts/build-auth-email-header.py`. Its reviewed SHA-256 is `fb0bd0bf35825fbdf70565c23687e7a1e593efcb6907cfba2a4e113d139a8d31`.

**Independent email image:** the website and the email artwork are separate. The SMTP sender remains `podrska@uskoci.rs`, while the 13 HTML files use `__USKOCI_EMAIL_HEADER_URL__` until deployment. The DEV deploy script creates a public, PNG-only `uskoci-email` Storage bucket if needed, uploads the exact reviewed image without overwriting another object, and checks its SHA-256 before changing Auth. Do not use a data URI or a newly generated logo. This does not require publishing or redesigning the website.

Before DEV application:

1. Run `python scripts/validate-auth-email-templates.py` and `node --check scripts/apply-auth-email-templates-dev.mjs`.
2. Supply a Management API personal access token to the local `SUPABASE_ACCESS_TOKEN` environment variable without putting it in source, GitHub Actions logs or a document. The token needs Auth config read/write and project API key secret-read permissions. The Supabase connector available for this project does not expose Auth config GET/PATCH or binary Storage upload.
3. Run `node scripts/apply-auth-email-templates-dev.mjs --apply-dev`. It targets only `leqcwgzvjsxugfgzdmth`, saves a local template/subject-only backup outside the repository, uploads and verifies the DEV public image, PATCHes only changed `mailer_subjects_*` and `mailer_templates_*_content` fields, then GETs and compares all 26 fields. Never commit the backup.
4. With verified Sandbox recipient addresses, test signup confirmation and password recovery on the DEV app. Confirm the exact native redirects `uskociapp://auth?form=login` and `uskociapp://oporavak`, expiry/error behavior, and the actual received HTML in Gmail. Other templates require their corresponding existing Auth action; preparation does not enable them.

Static HTML inspection is not evidence of Gmail, Outlook or Apple Mail rendering. Supabase notes that some mail scanners prefetch and consume one-time confirmation links; the existing app uses link-based verification, so verify this in actual received email before release. Do not change the Auth flow solely for this design package.

DEV readback on 29 November 2026: all 13 subjects and 13 bodies matched the reviewed source after a short Management API propagation delay. The public Storage image returned HTTP 200, `image/png`, and the exact reviewed SHA-256. One password-recovery request for the existing support account was accepted by Auth; Auth logs show `user_recovery_requested` with status 200 and no errors in that window. Inbox delivery, actual received-email rendering, and native-link behavior remain unverified.
