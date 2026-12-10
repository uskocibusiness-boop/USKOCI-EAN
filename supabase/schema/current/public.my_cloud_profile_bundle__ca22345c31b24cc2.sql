CREATE OR REPLACE FUNCTION public.my_cloud_profile_bundle()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  SELECT jsonb_build_object(
    'account', (SELECT to_jsonb(a) FROM public.app_accounts a WHERE a.id=(SELECT auth.uid())),
    'profiles', COALESCE((SELECT jsonb_agg(to_jsonb(p) ORDER BY CASE p.kind WHEN 'REQUESTER' THEN 0 ELSE 1 END) FROM public.app_profiles p WHERE p.account_id=(SELECT auth.uid())), '[]'::jsonb),
    'availabilityWindows', COALESCE((SELECT jsonb_agg(to_jsonb(w) ORDER BY w.starts_at) FROM public.profile_availability_windows w JOIN public.app_profiles p ON p.id=w.profile_id WHERE p.account_id=(SELECT auth.uid())), '[]'::jsonb),
    'availabilityRules', COALESCE((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.starts_on,r.start_time) FROM public.profile_availability_rules r JOIN public.app_profiles p ON p.id=r.profile_id WHERE p.account_id=(SELECT auth.uid())), '[]'::jsonb)
  );
$function$
