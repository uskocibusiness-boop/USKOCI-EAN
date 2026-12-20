// Isolated static preview only. No operator identity, deployment command,
// live navigation, remote resources, analytics or document copy in the app.
import { previewDocument, previewHeading } from '../../src/auth/document-preview.ts'

export const filenames=Object.freeze({
  terms:'uslovi-koriscenja',privacy:'politika-privatnosti',ai:'ai-i-dozvole',
  ranking:'prikaz-zadataka-i-prijava',deletion:'brisanje-naloga',support:'podrska',site:'privatnost-sajta',
})
const escape=text=>text.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
  .replaceAll('"','&quot;').replaceAll("'",'&#39;')

function shell(title,root,body) {
  return `<!doctype html>
<html lang="sr-Latn-RS"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow,noarchive,nosnippet">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self'; style-src 'self'; form-action 'none'; base-uri 'none'; connect-src 'none'">
<title>${escape(title)} · USKOČI · NACRT</title>
<link rel="icon" href="${root}brand/USKOCI_favicon_64.png">
<link rel="stylesheet" href="${root}assets/pravni.css">
</head><body id="top">
<nav><a href="${root}index.html"><img alt="USKOČI" src="${root}assets/full.webp"></a>
<div class="document-nav-links"><a href="${root}index.html">Dokumenti</a></div></nav>
<main>${body}</main>
<footer>USKOČI · Srbija · Interni nacrt za proveru</footer></body></html>\n`
}

export function renderTrialSite(input) {
  const preview=previewDocument(input)
  if (!preview) throw new TypeError('Invalid Serbian trial preview')
  /** @type {Record<string,string>} */
  const output={}
  const links=(root,skip)=>Object.entries(filenames).filter(([key])=>key!==skip)
    .map(([key,name])=>`<li><a href="${root}${name}.html">${escape(preview.pages[key].title)}</a></li>`).join('\n')
  output['index.html']=shell('Dokumenti','',`<h1>Dokumenti</h1>
<div class="notice">${escape(preview.notice)}</div>
<p>Izdanje ${escape(preview.edition)}</p>
<ul>${links('legal/')}</ul>`)
  for (const [key,slug] of Object.entries(filenames)) {
    const {title,paragraphs}=preview.pages[key]
    const rows=paragraphs.map(text=>{
      const tag=previewHeading(text)?'h2':'p'
      return `<${tag} data-document-text>${escape(text)}</${tag}>`
    })
    output['legal/'+slug+'.html']=shell(title,'../',`<div class="notice" data-document-text>NACRT ZA PROBU · ${escape(preview.edition)}</div>
<h1 data-document-text>${escape(title)}</h1>
${rows.join('\n')}
<div class="related"><h2>Ostali dokumenti</h2><ul>${links('',key)}</ul></div>`)
  }
  return output
}
