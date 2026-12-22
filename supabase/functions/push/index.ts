import { workerSwitch } from '../_shared/signal.ts'
import { worker } from './transport.ts'

const config = {
  ...workerSwitch('push',key=>Deno.env.get(key)),
  base: (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,''),
  service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  expoAuth: Deno.env.get('USKOCI_PUSH_AUTH'),
  access: Deno.env.get('EXPO_ACCESS_TOKEN') ?? '',
  network: fetch,
}

Deno.serve((request: Request) => worker(request,config))
