alter table public.items add column revision bigint not null default 1;

-- Keep the revision monotonic even for administrative updates.
create function public.advance_item_revision()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.revision := old.revision + 1;
  return new;
end;
$$;

create trigger advance_item_revision
before update on public.items
for each row execute function public.advance_item_revision();

create function public.sync_item(p_item jsonb, p_expected_revision bigint)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
  proposed public.items;
  saved public.items;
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

  -- Turn deletes into metadata-only rows even if a client sent a full note.
  if proposed.deleted_at is not null then
    proposed.title := '';
    proposed.content := '';
    proposed.icon := null;
    proposed.is_pinned := false;
    proposed.show_in_menu_bar := false;
    proposed.show_archived_in_menu_bar := false;
    proposed.created_at := proposed.deleted_at;
    proposed.updated_at := proposed.deleted_at;
    proposed.archived_at := null;
  end if;

  if p_expected_revision is null then
    insert into public.items (
      id, user_id, title, content, icon, is_pinned, show_in_menu_bar,
      show_archived_in_menu_bar, created_at, updated_at, deleted_at, archived_at
    ) values (
      proposed.id, proposed.user_id, proposed.title, proposed.content, proposed.icon,
      proposed.is_pinned, proposed.show_in_menu_bar, proposed.show_archived_in_menu_bar,
      proposed.created_at, proposed.updated_at, proposed.deleted_at, proposed.archived_at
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

  -- An unchanged retry after a lost response is already on the server.
  if row(
    proposed.title, proposed.content, proposed.icon, proposed.is_pinned,
    proposed.show_in_menu_bar, proposed.show_archived_in_menu_bar,
    proposed.created_at, proposed.updated_at, proposed.deleted_at, proposed.archived_at
  ) is not distinct from row(
    saved.title, saved.content, saved.icon, saved.is_pinned,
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

-- Coordinate this migration with the release of clients that call sync_item.
-- Older clients can still read their notes. Their uploads stay pending.
revoke insert, update, delete on public.items from authenticated;
