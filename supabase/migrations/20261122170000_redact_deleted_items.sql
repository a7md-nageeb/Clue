-- Keep the cursor, item ID, owner, revision, and deletion time available to
-- devices that have been offline, while clearing previously deleted content.
update public.items
set title = '',
    content = '',
    icon = null,
    is_pinned = false,
    show_in_menu_bar = false,
    show_archived_in_menu_bar = false,
    created_at = deleted_at,
    updated_at = deleted_at,
    archived_at = null
where deleted_at is not null;

alter table public.items add constraint items_deleted_metadata_only
check (
  deleted_at is null or (
    title = '' and content = '' and icon is null and archived_at is null
    and not is_pinned and not show_in_menu_bar and not show_archived_in_menu_bar
    and created_at = deleted_at and updated_at = deleted_at
  )
);
