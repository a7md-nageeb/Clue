begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(6);

insert into auth.users (id, aud, role, email) values
  ('10000000-0000-4000-8000-000000000041', 'authenticated', 'authenticated', 'h@example.test'),
  ('10000000-0000-4000-8000-000000000042', 'authenticated', 'authenticated', 'i@example.test');
insert into public.items (id, user_id, title, content)
values ('20000000-0000-4000-8000-000000000049', '10000000-0000-4000-8000-000000000042', 'I', 'Test note');

create function pg_temp.save(note_number int, body text, revision bigint)
returns jsonb language sql as $$
  select public.sync_item(jsonb_build_object(
    'id', '20000000-0000-4000-8000-' || lpad(note_number::text, 12, '0'),
    'user_id', '10000000-0000-4000-8000-000000000041',
    'title', 'H', 'content', body, 'is_pinned', false,
    'show_in_menu_bar', false, 'show_archived_in_menu_bar', false,
    'created_at', '2026-11-22T10:00:00Z', 'updated_at', '2026-11-22T10:00:00Z'
  ), revision);
$$;
create function pg_temp.cursor_of(note_number int)
returns text language sql as $$
  select sync_cursor::text from public.items
  where id = ('20000000-0000-4000-8000-' || lpad(note_number::text, 12, '0'))::uuid;
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000041","role":"authenticated"}';

select is(pg_temp.save(41, 'One', null)->>'others_cursor', '0',
  'The first note has no others, and another account''s notes do not count');
select is(pg_temp.save(42, 'Two', null)->>'others_cursor', pg_temp.cursor_of(41),
  'An insert returns the newest other note''s cursor');
select is(pg_temp.save(42, 'Two, edited', 1)->>'others_cursor', pg_temp.cursor_of(41),
  'An edit leaves out the note being saved');
select is(pg_temp.save(42, 'Two, edited', 1)->>'others_cursor', pg_temp.cursor_of(41),
  'So does a retry');
select is(pg_temp.save(41, 'One, edited', 1)->>'others_cursor', pg_temp.cursor_of(42),
  'A change to another note shows up');
select ok(not (pg_temp.save(42, 'Stale', 1) ? 'others_cursor'), 'A conflict does not return it');

select * from finish();
rollback;
