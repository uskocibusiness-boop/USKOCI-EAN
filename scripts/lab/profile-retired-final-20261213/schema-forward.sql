DROP TRIGGER z_w02_persistent_availability ON public.app_profiles;
DROP TRIGGER guard_worker_equipment_retired_v1 ON public.app_profiles;
DROP FUNCTION private.guard_persistent_availability();
DROP FUNCTION private.guard_worker_equipment_retired_v1();
DROP INDEX public.app_profiles_available_idx;
ALTER TABLE public.app_profiles DROP COLUMN available_now;
ALTER TABLE public.app_profiles DROP COLUMN tools;
ALTER TABLE public.app_profiles DROP COLUMN vehicles;
ALTER TABLE public.app_profiles DROP COLUMN available_now_expires_at;
