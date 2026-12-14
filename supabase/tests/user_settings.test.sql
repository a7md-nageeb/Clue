begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(9);

insert into auth.users (id, aud, role, email) values
  ('10000000-0000-4000-8000-000000000021', 'authenticated', 'authenticated', 'd@example.test'),
  ('10000000-0000-4000-8000-000000000022', 'authenticated', 'authenticated', 'e@example.test');

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000021","role":"authenticated"}';

select is(
  (public.save_home_chip_order('["key","card"]', 100)).home_chip_order,
  '["key","card"]'::jsonb, 'The first save is kept'
);
select is(
  (public.save_home_chip_order('["card","key"]', 50)).home_chip_order,
  '["key","card"]'::jsonb, 'An older save returns the newer order instead'
);
select is(
  (public.save_home_chip_order('["card"]', 100)).home_chip_order,
  '["key","card"]'::jsonb, 'A save at the same time keeps the stored order'
);
select is(
  (public.save_home_chip_order('["card"]', 200)).home_chip_order_updated_at,
  200::bigint, 'A newer save replaces the order'
);
select throws_ok(
  $$ select public.save_home_chip_order('["key", 3]', 300) $$,
  '22023', null, 'Only icon names are accepted'
);
select throws_ok(
  $$ insert into public.user_settings (user_id) values ('10000000-0000-4000-8000-000000000021') $$,
  '42501', null, 'Clients cannot write the table directly'
);

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000022","role":"authenticated"}';

select is(
  (select count(*) from public.user_settings), 0::bigint,
  'Another account cannot see the settings'
);
select is(
  (public.save_home_chip_order('[]', 10)).user_id,
  '10000000-0000-4000-8000-000000000022'::uuid, 'Each account saves its own row'
);

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';

select throws_ok(
  $$ select public.save_home_chip_order('[]', 10) $$,
  '42501', null, 'Signed-out callers cannot save'
);

select * from finish();
rollback;
