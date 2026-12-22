import { worker } from './worker.ts'

const config = {
  signals: Deno.env.get('USKOCI_MAINTENANCE_SIGNALS') === 'true',
  enabled: Deno.env.get('USKOCI_MAINTENANCE_ENABLED') === 'true',
  purge: Deno.env.get('USKOCI_CLEANUP_ENABLED') === 'true',
  base: (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,''),
  service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  secret: Deno.env.get('USKOCI_MAINTENANCE_JOB_TOKEN') ?? '',
  network: fetch,
}

Deno.serve((request: Request) => worker(request, config))
