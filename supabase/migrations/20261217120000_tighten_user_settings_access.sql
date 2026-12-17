-- Signed-out callers kept Supabase's default privileges on user_settings. Row
-- security already hid every row from them; this removes the privileges too.
-- Signed-in users keep read access only. Safe to run more than once.
revoke all privileges on table public.user_settings from public, anon, authenticated;
grant select on table public.user_settings to authenticated;
grant all privileges on table public.user_settings to service_role;
