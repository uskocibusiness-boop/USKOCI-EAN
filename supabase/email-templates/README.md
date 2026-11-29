# USKOČI Auth email templates — DEV preparation

The 13 HTML files and `manifest.json` contain exactly 13 subjects and 13 bodies from the supplied draft package, adapted to the current app's original branding. They do not change Auth providers, redirects, SMTP, rate limits or notification enable flags. Security notifications remain in their existing enabled/disabled state.

The header at `assets/brand/email/uskoci-auth-header.png` is composed from the unchanged `assets/brand/premium-entry/logo.png` (approved Figma asset, SHA-256 `870f2b26838a06a3f0f6c92c9fc61ddc238b777be53562bdf8fb0a14da44cb86`) and the app's `assets/generated/uskoci-rounded.ttf`. Rebuild with `python scripts/build-auth-email-header.py`. Its reviewed SHA-256 is `fb0bd0bf35825fbdf70565c23687e7a1e593efcb6907cfba2a4e113d139a8d31`.

**Independent email image:** the website and the email artwork are separate. The SMTP sender remains `podrska@uskoci.rs`, while the 13 HTML files use `__USKOCI_EMAIL_HEADER_URL__` until deployment. Upload the exact reviewed PNG to a public `uskoci-email` bucket on the DEV project, then set `USKOCI_EMAIL_HEADER_URL` to its public HTTPS object URL. The deploy script checks its SHA-256 before changing Auth. Do not use a data URI or a newly generated logo. This does not require publishing or redesigning the website.

Before DEV application:

1. Run `python scripts/validate-auth-email-templates.py` and `node --check scripts/apply-auth-email-templates-dev.mjs`.
2. Confirm that the DEV Storage public PNG returns the exact reviewed SHA-256. The deploy script enforces this. Only the original email header image belongs in this public bucket; private profile or agreement media must stay private.
3. Supply a Management API personal access token to the local `SUPABASE_ACCESS_TOKEN` environment variable without putting it in chat, source, GitHub Actions logs or a document. The Supabase connector available for this project does not expose Auth config GET/PATCH.
4. Set `USKOCI_EMAIL_HEADER_URL` to `https://leqcwgzvjsxugfgzdmth.supabase.co/storage/v1/object/public/uskoci-email/uskoci-auth-header.png`, then run `node scripts/apply-auth-email-templates-dev.mjs --apply-dev`. It targets only `leqcwgzvjsxugfgzdmth`, saves a local template/subject-only backup outside the repository, PATCHes only changed `mailer_subjects_*` and `mailer_templates_*_content` fields, then GETs and compares all 26 fields. Never commit the backup.
5. With verified Sandbox recipient addresses, test signup confirmation and password recovery on the DEV app. Confirm the exact native redirects `uskociapp://auth?form=login` and `uskociapp://oporavak`, expiry/error behavior, and the actual received HTML in Gmail. Other templates require their corresponding existing Auth action; preparation does not enable them.

Static HTML inspection is not evidence of Gmail, Outlook or Apple Mail rendering. Supabase notes that some mail scanners prefetch and consume one-time confirmation links; the existing app uses link-based verification, so verify this in actual received email before release. Do not change the Auth flow solely for this design package.
