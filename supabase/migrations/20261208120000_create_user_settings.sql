-- Per-account settings synced between devices. For now only the home chip
-- order: a JSON array of icon names, and when it last changed (Unix
-- milliseconds, from the device that changed it). Clients read the row
-- directly and write only through save_home_chip_order, which keeps the
-- newest order. Used by SupabaseSettingsBackend.swift and ChipOrderStore.kt.
create table public.user_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  home_chip_order jsonb not null default '[]'::jsonb
    check (pg_catalog.jsonb_typeof(home_chip_order) = 'array'),
  home_chip_order_updated_at bigint not null default 0
);

alter table public.user_settings enable row level security;

revoke all privileges on table public.user_settings from public, anon, authenticated;
grant select on table public.user_settings to authenticated;
grant all privileges on table public.user_settings to service_role;

create policy "Users can select their own settings"
  on public.user_settings for select to authenticated
  using ((select auth.uid()) = user_id);

-- Saves p_order unless the account already has an order at the same time or
-- later, and returns the row the server keeps either way.
create function public.save_home_chip_order(p_order jsonb, p_updated_at bigint)
returns public.user_settings
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
  saved public.user_settings;
begin
  if caller_id is null then
    raise exception 'Sign in to save settings' using errcode = '42501';
  end if;
  if p_order is null or pg_catalog.jsonb_typeof(p_order) <> 'array'
     or pg_catalog.jsonb_array_length(p_order) > 1000
     or pg_catalog.jsonb_path_exists(p_order, '$[*] ? (@.type() != "string")') then
    raise exception 'The chip order must be an array of icon names' using errcode = '22023';
  end if;
  if p_updated_at is null or p_updated_at < 0 then
    raise exception 'The chip order needs its change time' using errcode = '22023';
  end if;

  insert into public.user_settings as s (user_id, home_chip_order, home_chip_order_updated_at)
  values (caller_id, p_order, p_updated_at)
  on conflict (user_id) do update
    set home_chip_order = excluded.home_chip_order,
        home_chip_order_updated_at = excluded.home_chip_order_updated_at
    where excluded.home_chip_order_updated_at > s.home_chip_order_updated_at;

  select * into saved from public.user_settings where user_id = caller_id;
  return saved;
end;
$$;

revoke all privileges on function public.save_home_chip_order(jsonb, bigint) from public, anon, authenticated;
grant execute on function public.save_home_chip_order(jsonb, bigint) to authenticated;
