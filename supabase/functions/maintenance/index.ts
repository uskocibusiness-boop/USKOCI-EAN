import { workerSwitch } from '../_shared/signal.ts'
import { worker } from './worker.ts'

const config = {
  ...workerSwitch('maintenance',key=>Deno.env.get(key)),
  purge: Deno.env.get('USKOCI_CLEANUP_ENABLED') === 'true',
  base: (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,''),
  service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  network: fetch,
}

Deno.serve((request: Request) => worker(request, config))
