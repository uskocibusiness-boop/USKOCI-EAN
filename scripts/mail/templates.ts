import { languages, selectLanguage, type Language } from '../../supabase/functions/_shared/region/markets.ts'

export const authMailActions = ['signup','magiclink','recovery','email_change','reauthentication','invite'] as const
export type AuthMailAction = typeof authMailActions[number]
export type AuthMail = { subject: string; html: string; text: string }

export function isAuthMailAction(value: unknown): value is AuthMailAction {
  return typeof value === 'string' && (authMailActions as readonly string[]).includes(value)
}

type Copy = {
  confirmation: readonly [button: string, alternative: string, expiry: string, ignore: string]
  code: string
  expiry: string
  warning: string
  ignore: string
  actions: Record<AuthMailAction, readonly [title: string, instruction: string]>
}

const copy: Record<Language, Copy> = {
  'sr-Latn': {
    confirmation: ['Potvrdite e-poštu', 'Poruku ste otvorili na drugom uređaju? U aplikaciju unesite kod ispod.', 'Potvrda važi 10 minuta.', 'Ako niste započeli registraciju, zanemarite poruku.'],
    code: 'Jednokratni kod',
    expiry: 'Kod važi 10 minuta.',
    warning: 'Ne delite kod ni sa kim, čak ni sa podrškom.',
    ignore: 'Ako niste tražili ovaj kod, zanemarite poruku.',
    actions: {
      signup: ['Potvrdite adresu e-pošte', 'Dobro došli u USKOČI! Još jedan korak i vaš nalog je spreman.'],
      magiclink: ['Prijavite se', 'Unesite ovaj kod u aplikaciju USKOČI da biste se prijavili na svoj nalog.'],
      recovery: ['Oporavak lozinke', 'Unesite ovaj kod u aplikaciju USKOČI, a zatim izaberite novu lozinku.'],
      email_change: ['Promena adrese e-pošte', 'Unesite ovaj kod u aplikaciju USKOČI da biste potvrdili promenu adrese e-pošte.'],
      reauthentication: ['Potvrdite identitet', 'Unesite ovaj kod u aplikaciju USKOČI da biste nastavili sa traženom izmenom.'],
      invite: ['Poziv za USKOČI', 'Ako želite da prihvatite poziv, unesite ovaj kod u aplikaciju USKOČI.'],
    },
  },
  'sr-Cyrl': {
    confirmation: ['Потврдите е-пошту', 'Поруку сте отворили на другом уређају? У апликацију унесите код испод.', 'Потврда важи 10 минута.', 'Ако нисте започели регистрацију, занемарите поруку.'],
    code: 'Једнократни код',
    expiry: 'Код важи 10 минута.',
    warning: 'Не делите код ни са ким, чак ни са подршком.',
    ignore: 'Ако нисте тражили овај код, занемарите поруку.',
    actions: {
      signup: ['Потврдите адресу е-поште', 'Добро дошли у USKOČI! Још један корак и ваш налог је спреман.'],
      magiclink: ['Пријавите се', 'Унесите овај код у апликацију USKOČI да бисте се пријавили на свој налог.'],
      recovery: ['Опоравак лозинке', 'Унесите овај код у апликацију USKOČI, а затим изаберите нову лозинку.'],
      email_change: ['Промена адресе е-поште', 'Унесите овај код у апликацију USKOČI да бисте потврдили промену адресе е-поште.'],
      reauthentication: ['Потврдите идентитет', 'Унесите овај код у апликацију USKOČI да бисте наставили са траженом изменом.'],
      invite: ['Позив за USKOČI', 'Ако желите да прихватите позив, унесите овај код у апликацију USKOČI.'],
    },
  },
  bs: {
    confirmation: ['Potvrdite e-poštu', 'Poruku ste otvorili na drugom uređaju? U aplikaciju unesite kod ispod.', 'Potvrda vrijedi 10 minuta.', 'Ako niste započeli registraciju, zanemarite poruku.'],
    code: 'Jednokratni kod',
    expiry: 'Kod vrijedi 10 minuta.',
    warning: 'Ne dijelite kod ni s kim, čak ni s podrškom.',
    ignore: 'Ako niste tražili ovaj kod, zanemarite poruku.',
    actions: {
      signup: ['Potvrdite adresu e-pošte', 'Dobro došli u USKOČI! Još jedan korak i vaš račun je spreman.'],
      magiclink: ['Prijavite se', 'Unesite ovaj kod u aplikaciju USKOČI da biste se prijavili na svoj račun.'],
      recovery: ['Oporavak lozinke', 'Unesite ovaj kod u aplikaciju USKOČI, a zatim odaberite novu lozinku.'],
      email_change: ['Promjena adrese e-pošte', 'Unesite ovaj kod u aplikaciju USKOČI da biste potvrdili promjenu adrese e-pošte.'],
      reauthentication: ['Potvrdite identitet', 'Unesite ovaj kod u aplikaciju USKOČI da biste nastavili s traženom izmjenom.'],
      invite: ['Poziv za USKOČI', 'Ako želite prihvatiti poziv, unesite ovaj kod u aplikaciju USKOČI.'],
    },
  },
  hr: {
    confirmation: ['Potvrdite e-poštu', 'Otvorili ste poruku na drugom uređaju? U aplikaciju unesite kôd u nastavku.', 'Potvrda vrijedi 10 minuta.', 'Ako niste započeli registraciju, zanemarite poruku.'],
    code: 'Jednokratni kôd',
    expiry: 'Kôd vrijedi 10 minuta.',
    warning: 'Ne dijelite kôd ni s kim, čak ni s korisničkom podrškom.',
    ignore: 'Ako niste zatražili ovaj kôd, zanemarite poruku.',
    actions: {
      signup: ['Potvrdite adresu e-pošte', 'Dobro došli u USKOČI! Još jedan korak i vaš je račun spreman.'],
      magiclink: ['Prijavite se', 'Unesite ovaj kôd u aplikaciju USKOČI kako biste se prijavili na svoj račun.'],
      recovery: ['Oporavak lozinke', 'Unesite ovaj kôd u aplikaciju USKOČI pa odaberite novu lozinku.'],
      email_change: ['Promjena adrese e-pošte', 'Unesite ovaj kôd u aplikaciju USKOČI kako biste potvrdili promjenu adrese e-pošte.'],
      reauthentication: ['Potvrdite identitet', 'Unesite ovaj kôd u aplikaciju USKOČI kako biste nastavili s traženom izmjenom.'],
      invite: ['Poziv za USKOČI', 'Ako želite prihvatiti poziv, unesite ovaj kôd u aplikaciju USKOČI.'],
    },
  },
  sl: {
    confirmation: ['Potrdite e-poštni naslov', 'Ste sporočilo odprli v drugi napravi? V aplikacijo vnesite spodnjo kodo.', 'Potrditev velja 10 minut.', 'Če niste začeli registracije, prezrite to sporočilo.'],
    code: 'Koda za enkratno uporabo',
    expiry: 'Koda velja 10 minut.',
    warning: 'Kode ne delite z nikomer, niti s podporo.',
    ignore: 'Če kode niste zahtevali, prezrite to sporočilo.',
    actions: {
      signup: ['Potrdite e-poštni naslov', 'Dobrodošli v aplikaciji USKOČI! Samo še en korak do vašega računa.'],
      magiclink: ['Prijavite se', 'Za prijavo v svoj račun vnesite to kodo v aplikacijo USKOČI.'],
      recovery: ['Obnovitev gesla', 'V aplikacijo USKOČI vnesite to kodo in nato izberite novo geslo.'],
      email_change: ['Sprememba e-poštnega naslova', 'Za potrditev spremembe e-poštnega naslova vnesite to kodo v aplikacijo USKOČI.'],
      reauthentication: ['Potrdite svojo identiteto', 'Za nadaljevanje zahtevane spremembe vnesite to kodo v aplikacijo USKOČI.'],
      invite: ['Povabilo v USKOČI', 'Če želite sprejeti povabilo, vnesite to kodo v aplikacijo USKOČI.'],
    },
  },
  mk: {
    confirmation: ['Потврдете ја е-адресата', 'Ја отворивте пораката на друг уред? Внесете го кодот подолу во апликацијата.', 'Потврдата важи 10 минути.', 'Ако не сте ја започнале регистрацијата, занемарете ја пораката.'],
    code: 'Еднократен код',
    expiry: 'Кодот важи 10 минути.',
    warning: 'Не го споделувајте кодот со никого, дури ни со поддршката.',
    ignore: 'Ако не го побаравте овој код, занемарете ја пораката.',
    actions: {
      signup: ['Потврдете ја е-адресата', 'Добре дојдовте во USKOČI! Уште еден чекор и вашата сметка е подготвена.'],
      magiclink: ['Најавете се', 'Внесете го овој код во апликацијата USKOČI за да се најавите на вашата сметка.'],
      recovery: ['Обновување на лозинката', 'Внесете го овој код во апликацијата USKOČI, а потоа изберете нова лозинка.'],
      email_change: ['Промена на е-адресата', 'Внесете го овој код во апликацијата USKOČI за да ја потврдите промената на е-адресата.'],
      reauthentication: ['Потврдете го идентитетот', 'Внесете го овој код во апликацијата USKOČI за да продолжите со бараната промена.'],
      invite: ['Покана за USKOČI', 'Ако сакате да ја прифатите поканата, внесете го овој код во апликацијата USKOČI.'],
    },
  },
  sq: {
    confirmation: ['Konfirmoni emailin', 'E hapët mesazhin në një pajisje tjetër? Vendosni kodin e mëposhtëm në aplikacion.', 'Konfirmimi vlen për 10 minuta.', 'Nëse nuk e nisët ju regjistrimin, shpërfilleni mesazhin.'],
    code: 'Kodi njëpërdorimësh',
    expiry: 'Kodi vlen për 10 minuta.',
    warning: 'Mos ia jepni kodin askujt, as ekipit të mbështetjes.',
    ignore: 'Nëse nuk e keni kërkuar këtë kod, shpërfilleni mesazhin.',
    actions: {
      signup: ['Konfirmoni adresën e emailit', 'Mirë se vini në USKOČI! Vetëm edhe një hap dhe llogaria juaj do të jetë gati.'],
      magiclink: ['Hyni në llogari', 'Për të hyrë në llogarinë tuaj, vendosni këtë kod në aplikacionin USKOČI.'],
      recovery: ['Rikuperimi i fjalëkalimit', 'Vendosni këtë kod në aplikacionin USKOČI dhe zgjidhni një fjalëkalim të ri.'],
      email_change: ['Ndryshimi i adresës së emailit', 'Për të konfirmuar ndryshimin e adresës së emailit, vendosni këtë kod në aplikacionin USKOČI.'],
      reauthentication: ['Konfirmoni identitetin', 'Për të vazhduar me ndryshimin që kërkuat, vendosni këtë kod në aplikacionin USKOČI.'],
      invite: ['Ftesë për USKOČI', 'Për të pranuar ftesën, vendosni këtë kod në aplikacionin USKOČI.'],
    },
  },
  en: {
    confirmation: ['Verify email', 'Reading this on another device? Enter the code below in the app.', 'This confirmation expires in 10 minutes.', 'If you didn’t sign up, ignore this email.'],
    code: 'One-time code',
    expiry: 'This code expires in 10 minutes.',
    warning: 'Never share this code, even with support.',
    ignore: 'If you didn’t request this code, ignore this email.',
    actions: {
      signup: ['Verify your email', 'Welcome to USKOČI! One more step to finish setting up your account.'],
      magiclink: ['Sign in', 'Enter this code in the USKOČI app to sign in to your account.'],
      recovery: ['Reset your password', 'Enter this code in the USKOČI app, then choose a new password.'],
      email_change: ['Change your email address', 'Enter this code in the USKOČI app to confirm the change to your email address.'],
      reauthentication: ['Verify your identity', 'Enter this code in the USKOČI app to continue with the change you requested.'],
      invite: ['Invitation to USKOČI', 'To accept the invitation, enter this code in the USKOČI app.'],
    },
  },
}

// The verified public R53 mark, shared by every recipient. No
// unique URL, click handler, web font, external stylesheet or tracking pixel.
const mark = 'https://uskoci.rs/brand/apple_touch_icon_180.png'
const font = "Inter,-apple-system,BlinkMacSystemFont,'Segoe UI',Arial,sans-serif"

type Security = 'password_changed' | 'email_changed'
type SecurityCopy = { password_changed: string; email_changed: string; instruction: string; caution: string }
const supportEmail = 'podrska@uskoci.rs'
const security: Record<Language, SecurityCopy> = {
  'sr-Latn': {
    password_changed:'Vaša lozinka je promenjena', email_changed:'Adresa e-pošte je promenjena',
    instruction:'Ako ste vi napravili ovu izmenu, ne treba ništa više da uradite.',
    caution:`Ako niste, odmah pokrenite oporavak lozinke u aplikaciji i pišite na ${supportEmail}. Nikome ne šaljite svoju lozinku ili kod.`,
  },
  'sr-Cyrl': {
    password_changed:'Ваша лозинка је промењена', email_changed:'Адреса е-поште је промењена',
    instruction:'Ако сте ви направили ову измену, не треба ништа више да урадите.',
    caution:`Ако нисте, одмах покрените опоравак лозинке у апликацији и пишите на ${supportEmail}. Никоме не шаљите своју лозинку или код.`,
  },
  bs: {
    password_changed:'Vaša lozinka je promijenjena', email_changed:'Adresa e-pošte je promijenjena',
    instruction:'Ako ste vi napravili ovu promjenu, ne trebate učiniti ništa više.',
    caution:`Ako niste, odmah pokrenite oporavak lozinke u aplikaciji i pišite na ${supportEmail}. Nikome ne šaljite lozinku ili kôd.`,
  },
  hr: {
    password_changed:'Lozinka je promijenjena', email_changed:'Adresa e-pošte je promijenjena',
    instruction:'Ako ste vi napravili ovu promjenu, ne morate više ništa učiniti.',
    caution:`Ako niste, odmah pokrenite oporavak lozinke u aplikaciji i pišite na ${supportEmail}. Ne šaljite nikome lozinku ili kod.`,
  },
  sl: {
    password_changed:'Geslo je spremenjeno', email_changed:'E-poštni naslov je spremenjen',
    instruction:'Če ste spremembo opravili sami, vam ni treba storiti ničesar.',
    caution:`Sicer v aplikaciji takoj ponastavite geslo in pišite na ${supportEmail}. Gesla ali kode ne pošiljajte nikomur.`,
  },
  mk: {
    password_changed:'Лозинката е променета', email_changed:'Адресата на е-поштата е променета',
    instruction:'Ако вие ја направивте промената, не треба да правите ништо друго.',
    caution:`Ако не сте ја направиле вие, веднаш побарајте нова лозинка во апликацијата и пишете на ${supportEmail}. Не споделувајте ја лозинката или кодот со никого.`,
  },
  sq: {
    password_changed:'Fjalëkalimi u ndryshua', email_changed:'Adresa e emailit u ndryshua',
    instruction:'Nëse e bëtë ju këtë ndryshim, nuk keni nevojë të bëni asgjë tjetër.',
    caution:`Në të kundërt, kërkoni menjëherë rivendosjen e fjalëkalimit në aplikacion dhe shkruani në ${supportEmail}. Mos ia dërgoni askujt fjalëkalimin ose kodin.`,
  },
  en: {
    password_changed:'Your password has changed', email_changed:'Your email address has changed',
    instruction:'If you made this change, there’s nothing else you need to do.',
    caution:`If you didn’t, reset your password in the app and email ${supportEmail} immediately. Never send anyone your password or code.`,
  },
}

type MailInput = { action: AuthMailAction; language: string; token: string }

/** Render a preview with a synthetic code. Supabase Auth supplies the live code. */
export function renderAuthMail(input: MailInput): AuthMail {
  const { action, token, language } = input ?? {}
  if (!isAuthMailAction(action) || typeof token !== 'string'
    || token.length !== 6 || !/^[0-9]{6}$/.test(token)) throw new Error('INVALID_AUTH_MAIL')
  const lang = selectLanguage(typeof language === 'string' && language.length <= 48 ? [language] : [])
  return layout(fields(action, lang), token)
}

function fields(action: AuthMailAction | Security, lang: Language) {
  const { actions, code, expiry, warning, ignore, confirmation } = copy[lang]
  const notice = security[lang]
  const challenge = isAuthMailAction(action)
  const [title, instruction] = challenge ? actions[action] : [notice[action], notice.instruction]
  const subject = title.includes('USKOČI') ? title : 'USKOČI · ' + title
  if (action === 'signup') {
    const [button, alternative, deadline, skip] = confirmation
    return { lang: String(lang), subject, title, instruction, code: alternative, expiry: deadline, warning, ignore: skip, button }
  }
  return { lang: String(lang), subject, title, instruction, code, button: '', expiry: challenge ? expiry : '',
    warning: challenge ? warning : notice.caution, ignore: challenge ? ignore : '' }
}

function layout({ lang, subject, title, instruction, code, expiry, warning, ignore, button }: ReturnType<typeof fields>,
  token?: string): AuthMail {
  const text = [subject, instruction, button, token && code + '\n' + token + '\n' + expiry, warning, ignore]
    .filter(Boolean).join('\n\n')
  const html = `<!doctype html>
<html lang="${lang}" dir="ltr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="format-detection" content="telephone=no,date=no,address=no,email=no,url=no">
  <meta name="color-scheme" content="light dark">
  <meta name="supported-color-schemes" content="light dark">
  <title>${subject}</title>
  <style>
    @media screen and (max-width:440px) {
      .outer { padding:14px 10px !important }
      .inside { padding:24px 18px !important }
      h1 { font-size:24px !important;line-height:30px !important }
      .tint .digits { font-size:32px !important;letter-spacing:4px !important;padding-left:4px !important }
    }
    @media (prefers-color-scheme:dark) {
      .wash { background-color:#101A16 !important }
      .paper { background-color:#182620 !important;border-color:#34473E !important }
      .ink { color:#F8F9FA !important }
      .sub { color:#CDDAD3 !important }
      .green { color:#91E7C4 !important }
      .tint { background-color:#103D31 !important }
      .rule { border-color:#34473E !important }
    }
  </style>
</head>
<body class="wash" style="margin:0;padding:0;background-color:#F8F9FA;color:#17221D;font-family:${font}">
  <div aria-hidden="true" style="display:none;max-height:0;overflow:hidden;mso-hide:all">${instruction} ${expiry} ${warning}</div>
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" class="wash" style="background-color:#F8F9FA">
    <tr><td class="outer" align="center" style="padding:32px 12px">
      <!--[if mso]><table role="presentation" width="510" cellpadding="0" cellspacing="0" border="0"><tr><td><![endif]-->
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" class="paper" style="max-width:510px;background-color:#FFFFFF;border:1px solid #E2E8E3;border-radius:24px">
        <tr><td class="inside" align="center" style="padding:30px 30px 28px;font-family:${font}">
          <img src="${mark}" width="62" alt="" role="presentation" referrerpolicy="no-referrer" style="display:block;width:62px;height:auto;background-color:#FFFFFF;border:0;border-radius:50%">
          <p class="green" style="margin:4px 0 24px;color:#006B4F;font-size:17px;font-weight:800;line-height:22px;letter-spacing:1px">USKOČI</p>
          <h1 class="ink" style="margin:0 0 10px;color:#17221D;font-size:27px;line-height:34px;letter-spacing:-.6px;font-weight:700">${title}</h1>
          <p class="sub" style="margin:0 0 22px;color:#52605A;font-size:16px;line-height:24px">${instruction}</p>
${button ? `          <table role="presentation" cellpadding="0" cellspacing="0" border="0">
            <tr><td align="center" bgcolor="#006B4F" style="border-radius:16px;mso-padding-alt:15px 26px">
              <a href="{{ .ConfirmationURL }}" rel="noreferrer" style="display:inline-block;padding:15px 26px;color:#FFFFFF;font-family:${font};font-size:17px;line-height:22px;font-weight:700;text-decoration:none">${button}</a>
            </td></tr>
          </table>
          <p class="sub" style="margin:10px 0 22px;color:#52605A;font-size:14px;line-height:20px">${expiry}</p>
          <p class="sub rule" style="margin:0 0 6px;padding:18px 6px 0;border-top:1px solid #E2E8E3;color:#52605A;font-size:15px;line-height:22px">${code}</p>
          <p class="digits ink" dir="ltr" style="margin:0;color:#17221D;font-family:Consolas,'Courier New',monospace;font-size:24px;line-height:32px;letter-spacing:4px;user-select:all;white-space:nowrap"><strong>${token}</strong></p>` : token ? `          <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">
            <tr><td class="tint" align="center" style="padding:18px 6px 17px;border-radius:18px;background-color:#E8F4ED;font-family:${font}">
              <p class="green" style="margin:0;color:#006B4F;font-size:14px;line-height:20px;font-weight:700">${code}</p>
              <p class="digits ink" dir="ltr" style="margin:4px 0;padding-left:6px;color:#17221D;font-family:Consolas,'Courier New',monospace;font-size:36px;line-height:46px;letter-spacing:6px;font-variant-numeric:tabular-nums;white-space:nowrap;user-select:all;speak-as:digits"><strong>${token}</strong></p>
              <p class="sub" style="margin:0;color:#52605A;font-size:14px;line-height:20px">${expiry}</p>
            </td></tr>
          </table>` : ''}
          <p class="ink" style="margin:20px 0 0;color:#17221D;font-weight:600;font-size:15px;line-height:22px">${warning}</p>
${ignore ? `          <p class="sub rule" style="margin:20px 0 0;padding-top:17px;border-top:1px solid #E2E8E3;color:#52605A;font-size:14px;line-height:21px">${ignore}</p>` : ''}
        </td></tr>
      </table>
      <!--[if mso]></td></tr></table><![endif]-->
    </td></tr>
  </table>
</body>
</html>`
  return { subject, html, text }
}

const events = {
  confirmation: 'signup', recovery: 'recovery', magic_link: 'magiclink', email_change: 'email_change',
  reauthentication: 'reauthentication', invite: 'invite',
  password_changed_notification: 'password_changed', email_changed_notification: 'email_changed',
} as const

/** Go templates for native Auth SMTP. Only fixed translations are emitted.
 * Metadata selects a branch; only Auth supplies a link, exclusively for signup. */
export function nativeMail() {
  const result: Record<string, { subject: string; html: string }> = {}
  for (const [name, action] of Object.entries(events)) {
    const variants = languages.map(lang => fields(action, lang))
    const fallback = variants[0]
    const compiled = { ...fallback }
    for (const key of Object.keys(fallback) as (keyof typeof fallback)[]) {
      const values = variants.filter(v => v[key] !== fallback[key])
      if (!values.length) continue
      compiled[key] = values.map((v, i) => '{{ ' + (i ? 'else ' : '') +
        'if eq (printf "%v" .Data.language) "' + v.lang + '" }}' + v[key]).join('') +
        '{{ else }}' + fallback[key] + '{{ end }}'
    }
    const { subject, html } = layout(compiled, isAuthMailAction(action) ? '{{ .Token }}' : undefined)
    result[name] = { subject, html }
  }
  return result
}
