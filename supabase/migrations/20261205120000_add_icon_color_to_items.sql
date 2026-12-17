-- Icon colours (docs/native-migration/icon-colors.md). Null means the default
-- grey, which is never stored.
-- Safe to run more than once, and on a database where the deleted-rows
-- constraint (20261122170000_redact_deleted_items.sql) isn't deployed yet.
alter table public.items add column if not exists icon_color text;

alter table public.items drop constraint if exists items_icon_color_known;
alter table public.items add constraint items_icon_color_known
check (icon_color is null or icon_color in ('blue', 'red', 'yellow', 'green', 'purple'));

-- Deleted rows stay metadata-only, colour included. Only where that rule
-- already exists: adding it fresh needs the redaction migration first.
do $$
begin
  if exists (
    select 1 from pg_catalog.pg_constraint
    where conname = 'items_deleted_metadata_only' and conrelid = 'public.items'::regclass
  ) then
    alter table public.items drop constraint items_deleted_metadata_only;
    alter table public.items add constraint items_deleted_metadata_only
    check (
      deleted_at is null or (
        title = '' and content = '' and icon is null and icon_color is null and archived_at is null
        and not is_pinned and not show_in_menu_bar and not show_archived_in_menu_bar
        and created_at = deleted_at and updated_at = deleted_at
      )
    );
  end if;
end;
$$;

-- Same as before, plus icon_color. Clients that don't know about colours
-- (the Flutter app, older native builds) send no icon_color key: their saves
-- keep the colour already on the server instead of clearing it.
create or replace function public.sync_item(p_item jsonb, p_expected_revision bigint)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
  proposed public.items;
  saved public.items;
  sends_color boolean := p_item ? 'icon_color';
begin
  if caller_id is null or (p_item->>'user_id')::uuid is distinct from caller_id then
    raise exception 'Item owner must match the signed-in account' using errcode = '42501';
  end if;

  -- Take the account lock before locking any item row. The cursor trigger
  -- uses this same lock until commit.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('clue:items:' || caller_id::text, 0)
  );

  proposed := pg_catalog.jsonb_populate_record(null::public.items, p_item);
  proposed.user_id := caller_id;
  -- Unknown colours from a newer client read as the default.
  if proposed.icon_color is not null
     and proposed.icon_color not in ('blue', 'red', 'yellow', 'green', 'purple') then
    proposed.icon_color := null;
  end if;

  -- Turn deletes into metadata-only rows even if a client sent a full note.
  if proposed.deleted_at is not null then
    proposed.title := '';
    proposed.content := '';
    proposed.icon := null;
    proposed.icon_color := null;
    proposed.is_pinned := false;
    proposed.show_in_menu_bar := false;
    proposed.show_archived_in_menu_bar := false;
    proposed.created_at := proposed.deleted_at;
    proposed.updated_at := proposed.deleted_at;
    proposed.archived_at := null;
    sends_color := true;
  end if;

  if p_expected_revision is null then
    insert into public.items (
      id, user_id, title, content, icon, icon_color, is_pinned, show_in_menu_bar,
      show_archived_in_menu_bar, created_at, updated_at, deleted_at, archived_at
    ) values (
      proposed.id, proposed.user_id, proposed.title, proposed.content, proposed.icon,
      proposed.icon_color, proposed.is_pinned, proposed.show_in_menu_bar,
      proposed.show_archived_in_menu_bar, proposed.created_at, proposed.updated_at,
      proposed.deleted_at, proposed.archived_at
    ) on conflict (id) do nothing
    returning * into saved;
    if found then
      return jsonb_build_object('outcome', 'saved', 'item', to_jsonb(saved));
    end if;
  end if;

  select * into saved from public.items
  where id = proposed.id and user_id = caller_id
  for update;

  if not found then
    return jsonb_build_object('outcome', 'missing');
  end if;

  if not sends_color then
    proposed.icon_color := saved.icon_color;
  end if;

  -- An unchanged retry after a lost response is already on the server.
  if row(
    proposed.title, proposed.content, proposed.icon, proposed.icon_color, proposed.is_pinned,
    proposed.show_in_menu_bar, proposed.show_archived_in_menu_bar,
    proposed.created_at, proposed.updated_at, proposed.deleted_at, proposed.archived_at
  ) is not distinct from row(
    saved.title, saved.content, saved.icon, saved.icon_color, saved.is_pinned,
    saved.show_in_menu_bar, saved.show_archived_in_menu_bar,
    saved.created_at, saved.updated_at, saved.deleted_at, saved.archived_at
  ) then
    return jsonb_build_object('outcome', 'saved', 'item', to_jsonb(saved));
  end if;

  if saved.revision is distinct from p_expected_revision then
    return jsonb_build_object('outcome', 'conflict', 'item', to_jsonb(saved));
  end if;

  update public.items set
    title = proposed.title,
    content = proposed.content,
    icon = proposed.icon,
    icon_color = proposed.icon_color,
    is_pinned = proposed.is_pinned,
    show_in_menu_bar = proposed.show_in_menu_bar,
    show_archived_in_menu_bar = proposed.show_archived_in_menu_bar,
    created_at = proposed.created_at,
    updated_at = proposed.updated_at,
    deleted_at = proposed.deleted_at,
    archived_at = proposed.archived_at
  where id = proposed.id and user_id = caller_id
  returning * into saved;

  return jsonb_build_object('outcome', 'saved', 'item', to_jsonb(saved));
end;
$$;

revoke all privileges on function public.sync_item(jsonb, bigint) from public, anon, authenticated;
grant execute on function public.sync_item(jsonb, bigint) to authenticated;
