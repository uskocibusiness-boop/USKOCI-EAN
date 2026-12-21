-- Only newly created preference rows inherit this value. Existing opt-outs,
-- quiet hours, other categories and device registrations remain untouched.
alter table private.preferences alter column tasks set default true;
