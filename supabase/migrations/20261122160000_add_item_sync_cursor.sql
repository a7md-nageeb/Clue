create sequence public.item_sync_cursor_seq as bigint;
revoke all privileges on sequence public.item_sync_cursor_seq from public, anon, authenticated;

-- Give existing rows a position so a fresh device can read the whole library.
alter table public.items
  add column sync_cursor bigint not null default nextval('public.item_sync_cursor_seq');

alter table public.items alter column sync_cursor drop default;
create unique index items_user_sync_cursor_idx on public.items (user_id, sync_cursor);

create function public.assign_item_sync_cursor()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- A client must never see a higher cursor while an earlier write for the
  -- same account is uncommitted. Keep the account lock until commit.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('clue:items:' || coalesce(new.user_id::text, ''), 0)
  );
  new.sync_cursor := pg_catalog.nextval('public.item_sync_cursor_seq');
  return new;
end;
$$;

revoke all privileges on function public.assign_item_sync_cursor()
  from public, anon, authenticated;

create trigger assign_item_sync_cursor
before insert or update on public.items
for each row execute function public.assign_item_sync_cursor();
