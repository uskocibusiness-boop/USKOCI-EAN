import { worker } from './transport.ts'

const config = {
  signals: Deno.env.get('USKOCI_PUSH_SIGNALS') === 'true',
  enabled: Deno.env.get('USKOCI_PUSH_ENABLED') === 'true',
  base: (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,''),
  service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  secret: Deno.env.get('USKOCI_PUSH_JOB_TOKEN') ?? '',
  expoAuth: Deno.env.get('USKOCI_PUSH_AUTH'),
  access: Deno.env.get('EXPO_ACCESS_TOKEN') ?? '',
  network: fetch,
}

Deno.serve((request: Request) => worker(request,config))
