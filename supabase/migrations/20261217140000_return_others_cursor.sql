-- A saved upload also returns others_cursor: the newest sync_cursor among the
-- account's other notes. A device whose checkpoint is already there has
-- missed nothing, so it can move past its own write without downloading.
-- It is read under the account lock, so no other write can slip in between.
-- Older clients ignore the new key. The rest is unchanged from
-- 20261205120000_add_icon_color_to_items.sql.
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
  others_cursor bigint;
begin
  if caller_id is null or (p_item->>'user_id')::uuid is distinct from caller_id then
    raise exception 'Item owner must match the signed-in account' using errcode = '42501';
  end if;

  -- Take the account lock before locking any item row. The cursor trigger
  -- uses this same lock until commit.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('clue:items:' || caller_id::text, 0)
  );

  select coalesce(max(sync_cursor), 0) into others_cursor from public.items
  where user_id = caller_id and id is distinct from (p_item->>'id')::uuid;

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
      return jsonb_build_object(
        'outcome', 'saved', 'item', to_jsonb(saved), 'others_cursor', others_cursor
      );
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
    return jsonb_build_object(
      'outcome', 'saved', 'item', to_jsonb(saved), 'others_cursor', others_cursor
    );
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

  return jsonb_build_object(
    'outcome', 'saved', 'item', to_jsonb(saved), 'others_cursor', others_cursor
  );
end;
$$;

revoke all privileges on function public.sync_item(jsonb, bigint) from public, anon, authenticated;
grant execute on function public.sync_item(jsonb, bigint) to authenticated;
