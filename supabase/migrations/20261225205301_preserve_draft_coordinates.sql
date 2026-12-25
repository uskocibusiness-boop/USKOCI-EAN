-- Keep the exact double precision pair when drafts.points builds JSONB,
-- including for older clients comparing their submitted and saved pins.
-- Scope only to this writer. The caller's float output setting is restored.
alter function private.update_drafts(uuid,text,jsonb) set extra_float_digits to 1;
