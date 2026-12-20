import { serveMedia } from './server.ts'

const env = {
  base: (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,''),
  anon: Deno.env.get('SUPABASE_ANON_KEY') ?? '',
  service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  fetch,
}

Deno.serve((request: Request) => serveMedia(request,env))
