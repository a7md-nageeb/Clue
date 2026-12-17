-- Per-account settings synced between devices. For now only the home chip
-- order: a list of icon names, and when it last changed (Unix milliseconds,
-- from the device that changed it). Clients read the row directly and write
-- only through save_home_chip_order, which keeps the newest order. Used by
-- SupabaseSettingsBackend.swift and ChipOrderStore.kt.
-- Copied from production, where it was first applied by hand.
create table public.user_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  home_chip_order text[] not null default '{}',
  home_chip_order_updated_at bigint not null default 0
);

alter table public.user_settings enable row level security;

create policy "Users read their own settings"
  on public.user_settings for select to authenticated
  using ((select auth.uid()) = user_id);

revoke insert, update, delete on table public.user_settings from authenticated;
grant select on table public.user_settings to authenticated;

-- Saves p_order unless the account already has an order at the same time or
-- later, and returns the row the server keeps either way.
create function public.save_home_chip_order(p_order text[], p_updated_at bigint)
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
  if pg_catalog.cardinality(p_order) > 2000 then
    raise exception 'Too many chips' using errcode = '22023';
  end if;

  insert into public.user_settings (user_id, home_chip_order, home_chip_order_updated_at)
  values (caller_id, coalesce(p_order, '{}'), p_updated_at)
  on conflict (user_id) do update
    set home_chip_order = excluded.home_chip_order,
        home_chip_order_updated_at = excluded.home_chip_order_updated_at
    where public.user_settings.home_chip_order_updated_at < excluded.home_chip_order_updated_at;

  select * into saved from public.user_settings where user_id = caller_id;
  return saved;
end;
$$;

revoke all privileges on function public.save_home_chip_order(text[], bigint) from public, anon, authenticated;
grant execute on function public.save_home_chip_order(text[], bigint) to authenticated;
