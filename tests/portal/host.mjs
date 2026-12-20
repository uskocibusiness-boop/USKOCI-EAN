// Private, ephemeral test transport. Bind only to loopback, with a public
// local project key supplied on stdin. No configuration is written to disk.
import http from 'node:http'
import { readFile } from 'node:fs/promises'
import { createInterface } from 'node:readline'
import { once } from 'node:events'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import worker from '../../web/rights/worker.mjs'
import { languages } from '../../web/rights/labels.mjs'

const root = resolve(dirname(fileURLToPath(import.meta.url)),'..','..')
const input = createInterface({input:process.stdin})
const [key] = await once(input,'line')
if (!/^sb_publishable_[a-zA-Z0-9_-]{12,200}$/.test(key)) process.exit(2)
const files = new Map(['page.html','portal.mjs','labels.mjs','portal.css','logo.png','symbol.png']
  .map(name => ['/prava/'+name, resolve(root,name.endsWith('.png')?'assets/brand':'web/rights',name)]))
const limiter = maximum => {
  const calls = new Map()
  return {limit:({key})=>{
    const window = Math.floor(Date.now()/60000)
    const id = window+':'+key
    const hits = (calls.get(id)??0)+1
    calls.set(id,hits)
    return {success:hits <= maximum}
  }}
}
const env = {
  MODE:'local',
  PUBLISHABLE_KEY:key,
  SUPABASE_ORIGIN:'http://127.0.0.1:57521',
  CONTACT:'portal@uskoci.test',
  NOTICES:Object.fromEntries(Object.keys(languages).map(lang=>[lang,{
    version:'trial.1',path:'/legal/test',summary:lang==='en'?'Local test with fictional data.':
      'Lokalna proba. Koristite samo izmišljene podatke. Poruka ostaje na lokalnom serveru.',
  }])),
  CODE_LIMIT:limiter(1), AUTH_LIMIT:limiter(10),
  ASSETS:{fetch:async request=>{
    const file = files.get(new URL(request.url).pathname)
    return file?new Response(await readFile(file)):new Response(null,{status:404})
  }},
}
const server = http.createServer(async (req,res)=>{
  try {
    if (req.headers.host!==new URL(env.PORTAL_ORIGIN).host || !req.url.startsWith('/') || req.url.startsWith('//')) {
      res.writeHead(403).end()
      return
    }
    if (req.url==='/legal/test' && req.method==='GET') {
      res.writeHead(200,{'Content-Type':'text/plain; charset=utf-8','Cache-Control':'no-store'})
      res.end('Lokalna proba · Bez stvarnih zahteva.')
      return
    }
    const chunks = []
    let size = 0
    for await (const chunk of req) {
      size += chunk.length
      if (size > 16384) {res.writeHead(413).end(); return}
      chunks.push(chunk)
    }
    const request = new Request(env.PORTAL_ORIGIN+req.url,{
      method:req.method,headers:req.headers,body:size?Buffer.concat(chunks):undefined,
    })
    const result = await worker.fetch(request,env)
    res.writeHead(result.status,Object.fromEntries(result.headers))
    res.end(Buffer.from(await result.arrayBuffer()))
  } catch { res.writeHead(500).end() }
})
server.listen(0,'127.0.0.1')
await once(server,'listening')
env.PORTAL_ORIGIN='http://127.0.0.1:'+server.address().port
process.stdout.write(env.PORTAL_ORIGIN+'\n')
const stop = () => {server.closeAllConnections(); server.close(()=>process.exit(0))}
input.on('close',stop)
setTimeout(stop,140000).unref()
