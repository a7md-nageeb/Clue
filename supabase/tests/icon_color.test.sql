begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(9);

insert into auth.users (id, aud, role, email)
values ('10000000-0000-4000-8000-000000000011', 'authenticated', 'authenticated', 'c@example.test');

-- A note payload; `color` is left out entirely when `send_color` is false,
-- like the Flutter app and older native builds.
create function pg_temp.payload(body text, color text, send_color boolean default true, deleted boolean default false)
returns jsonb language sql as $$
  select jsonb_build_object(
    'id', '20000000-0000-4000-8000-000000000011',
    'user_id', '10000000-0000-4000-8000-000000000011',
    'title', 'Gym locker',
    'content', body,
    'icon', 'key',
    'is_pinned', false,
    'show_in_menu_bar', false,
    'show_archived_in_menu_bar', false,
    'created_at', '2026-12-05T10:00:00Z',
    'updated_at', '2026-12-05T10:00:00Z',
    'archived_at', null,
    'deleted_at', case when deleted then '2026-12-05T11:00:00Z' end
  ) || case when send_color then jsonb_build_object('icon_color', color) else '{}'::jsonb end;
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000011","role":"authenticated"}';

select is(
  public.sync_item(pg_temp.payload('1234', 'yellow'), null)#>>'{item,icon_color}',
  'yellow', 'A new note keeps its colour'
);
select is(
  public.sync_item(pg_temp.payload('1234', 'yellow'), null)#>>'{item,revision}',
  '1', 'Retrying the same coloured insert is unchanged'
);
select is(
  public.sync_item(pg_temp.payload('5678', null, false), 1)#>>'{item,icon_color}',
  'yellow', 'A save without icon_color (older app) keeps the colour'
);
select is(
  public.sync_item(pg_temp.payload('5678', null, false), 1)#>>'{item,revision}',
  '2', 'Retrying an older-app save is unchanged'
);
select is(
  public.sync_item(pg_temp.payload('5678', 'green'), 2)#>>'{item,icon_color}',
  'green', 'A colour-aware save can change the colour'
);
select ok(
  (public.sync_item(pg_temp.payload('5678', null), 3)#>'{item,icon_color}') = 'null'::jsonb,
  'Sending null sets the colour back to grey'
);
select is(
  public.sync_item(pg_temp.payload('5678', 'magenta'), 4)->>'outcome',
  'saved', 'An unknown colour is accepted'
);
select ok(
  (select icon_color is null from public.items where id = '20000000-0000-4000-8000-000000000011'),
  'An unknown colour is stored as grey'
);
select ok(
  (public.sync_item(pg_temp.payload('5678', 'red', true, true), 4)#>'{item,icon_color}') = 'null'::jsonb,
  'Deleting clears the colour'
);

reset role;
select * from finish();
rollback;
