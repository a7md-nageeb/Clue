begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(34);

insert into auth.users (id, aud, role, email)
values
  ('10000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'a@example.test'),
  ('10000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'b@example.test');

insert into public.items (id, user_id, title, content)
values ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000002', 'B', 'Test note');

create function pg_temp.note_payload(
  note_number int, owner_number int, body text, deleted boolean default false
)
returns jsonb language sql as $$
  select jsonb_build_object(
    'id', '20000000-0000-4000-8000-' || lpad(note_number::text, 12, '0'),
    'user_id', '10000000-0000-4000-8000-' || lpad(owner_number::text, 12, '0'),
    'title', 'A',
    'content', body,
    'is_pinned', false,
    'show_in_menu_bar', false,
    'show_archived_in_menu_bar', true,
    'created_at', '2026-11-22T10:00:00Z',
    'updated_at', '2026-11-22T10:00:00Z',
    'archived_at', '2026-11-22T10:00:00Z',
    'deleted_at', case when deleted then '2026-11-22T10:00:00Z' end
  );
$$;

select ok(
  not has_any_column_privilege('anon', 'public.items', 'SELECT,INSERT,UPDATE,REFERENCES')
    and not has_table_privilege('anon', 'public.items', 'DELETE,TRUNCATE,TRIGGER'),
  'Anonymous callers have no note privileges'
);
select ok(
  not has_table_privilege('authenticated', 'public.items', 'TRUNCATE,REFERENCES,TRIGGER'),
  'Signed-in callers cannot perform table-wide operations'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}';

select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Original'), null)->>'outcome',
  'saved', 'A can create their own note'
);
select is(
  (select array_agg(title order by title) from public.items),
  array['A']::text[], 'A can read only their own note'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Original'), null)#>>'{item,revision}',
  '1', 'Retrying a committed insert returns its existing revision'
);
do $$
begin
  perform set_config(
    'clue_test.initial_cursor',
    (select sync_cursor::text from public.items where id = '20000000-0000-4000-8000-000000000001'),
    true
  );
end;
$$;
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Device 1'), 1)#>>'{item,revision}',
  '2', 'The first edit based on revision 1 advances the revision'
);
select ok(
  (select sync_cursor from public.items where id = '20000000-0000-4000-8000-000000000001')
    > current_setting('clue_test.initial_cursor')::bigint,
  'An edit advances the download cursor'
);
do $$
begin
  perform set_config(
    'clue_test.edited_cursor',
    (select sync_cursor::text from public.items where id = '20000000-0000-4000-8000-000000000001'),
    true
  );
end;
$$;
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Device 2'), 1)->>'outcome',
  'conflict', 'Another edit based on revision 1 receives a conflict'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Device 2'), 1)#>>'{item,content}',
  'Device 1', 'A conflict returns the currently saved note to its owner'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Device 1'), 1)#>>'{item,revision}',
  '2', 'A committed edit retry is idempotent'
);
select is(
  (select sync_cursor from public.items where id = '20000000-0000-4000-8000-000000000001'),
  current_setting('clue_test.edited_cursor')::bigint,
  'An idempotent retry leaves the download cursor unchanged'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Stale delete', true), 1)->>'outcome',
  'conflict', 'A stale deletion does not delete a newer edit'
);
select is(
  public.sync_item(jsonb_build_object(
    'id', '20000000-0000-4000-8000-000000000001',
    'user_id', '10000000-0000-4000-8000-000000000001',
    'deleted_at', '2026-11-22T10:00:00Z'
  ), 2)#>>'{item,revision}',
  '3', 'Deleting the current revision writes a versioned tombstone'
);
select ok(
  exists (
    select 1 from public.items
    where id = '20000000-0000-4000-8000-000000000001'
      and title = '' and content = '' and icon is null and archived_at is null
      and not is_pinned and not show_in_menu_bar and not show_archived_in_menu_bar
      and created_at = deleted_at and updated_at = deleted_at
  ),
  'A tombstone retains sync metadata without note content'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Legacy payload text', true), 2)#>>'{item,revision}',
  '3', 'A retry with deleted content reuses the cleared tombstone'
);
select ok(
  exists (
    select 1 from public.items
    where id = '20000000-0000-4000-8000-000000000001'
      and sync_cursor > current_setting('clue_test.edited_cursor')::bigint
      and deleted_at is not null
  ),
  'A deletion appears in the next download'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Offline edit'), 2)->>'outcome',
  'conflict', 'A stale edit does not resurrect the deleted note'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Device 1'), 3)#>>'{item,revision}',
  '4', 'Undo can restore the note after the delete was acknowledged'
);
select is(
  public.sync_item(pg_temp.note_payload(1, 1, 'Unversioned draft'), null)->>'outcome',
  'conflict', 'An existing note cannot be overwritten without its revision'
);
select is(
  public.sync_item(pg_temp.note_payload(4, 1, 'Original'), null)->>'outcome',
  'saved', 'A can create a second test note'
);
select is(
  public.sync_item(pg_temp.note_payload(4, 1, 'Device 2'), 1)#>>'{item,revision}',
  '2', 'Device 2 can also reconnect first'
);
select is(
  public.sync_item(pg_temp.note_payload(4, 1, 'Device 1'), 1)#>>'{item,content}',
  'Device 2', 'Reversing reconnect order still preserves the first saved edit'
);
select throws_ok(
  $$select public.sync_item(pg_temp.note_payload(3, 2, 'Wrong owner'), null)$$,
  '42501', null, 'A cannot create a note owned by B'
);
select is(
  public.sync_item(pg_temp.note_payload(2, 1, 'Wrong owner'), 1),
  '{"outcome":"missing"}'::jsonb, 'A cannot read or change B’s note through sync'
);
select is(
  public.sync_item(pg_temp.note_payload(2, 1, 'Wrong owner', true), 1),
  '{"outcome":"missing"}'::jsonb, 'A cannot delete B’s note through sync'
);
select throws_ok(
  $$update public.items set content = 'Legacy update'$$,
  '42501', null, 'Older clients cannot update notes without a revision check'
);
select throws_ok(
  $$insert into public.items (id, title, content)
    values ('20000000-0000-4000-8000-000000000003', 'Legacy insert', 'Test')$$,
  '42501', null, 'Older clients cannot insert directly'
);
select throws_ok(
  $$delete from public.items$$,
  '42501', null, 'Older clients cannot delete directly'
);

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}';

select is(
  (select array_agg(title order by title) from public.items),
  array['B']::text[], 'B can still read their own note'
);
select is(
  (select content from public.items where id = '20000000-0000-4000-8000-000000000002'),
  'Test note', 'B’s note text survives attempts from A'
);
select is(
  (select deleted_at from public.items where id = '20000000-0000-4000-8000-000000000002'),
  null::timestamptz, 'B’s note remains active'
);

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';

select throws_ok(
  'select id from public.items', '42501', null, 'Anonymous reads are denied'
);
select throws_ok(
  $$select public.sync_item(pg_temp.note_payload(3, 1, 'Anonymous'), null)$$,
  '42501', null, 'Anonymous sync calls are denied'
);
select throws_ok(
  $$insert into public.items (id, title, content)
    values ('20000000-0000-4000-8000-000000000003', 'Guest', 'Test note')$$,
  '42501', null, 'Anonymous direct writes are denied'
);

reset role;
select * from finish();
rollback;
