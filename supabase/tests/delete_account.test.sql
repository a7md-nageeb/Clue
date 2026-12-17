begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(7);

insert into auth.users (id, aud, role, email) values
  ('10000000-0000-4000-8000-000000000031', 'authenticated', 'authenticated', 'f@example.test'),
  ('10000000-0000-4000-8000-000000000032', 'authenticated', 'authenticated', 'g@example.test');
insert into public.items (id, user_id, title, content) values
  ('20000000-0000-4000-8000-000000000031', '10000000-0000-4000-8000-000000000031', 'F', 'Test note'),
  ('20000000-0000-4000-8000-000000000032', '10000000-0000-4000-8000-000000000032', 'G', 'Test note');
insert into public.user_settings (user_id) values
  ('10000000-0000-4000-8000-000000000031'),
  ('10000000-0000-4000-8000-000000000032');

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
select throws_ok(
  $$ select public.delete_account() $$,
  '42501', null, 'Signed-out callers cannot delete an account'
);

set local role authenticated;
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000031","role":"authenticated"}';
select lives_ok($$ select public.delete_account() $$, 'A user can delete their own account');
select lives_ok($$ select public.delete_account() $$, 'Deleting it again succeeds');

reset role;
select is(
  (select count(*) from auth.users where id = '10000000-0000-4000-8000-000000000031'),
  0::bigint, 'The account is gone'
);
select is(
  (select count(*) from public.items where user_id = '10000000-0000-4000-8000-000000000031')
    + (select count(*) from public.user_settings where user_id = '10000000-0000-4000-8000-000000000031'),
  0::bigint, 'Its notes and settings are gone'
);
select is(
  (select count(*) from auth.users where id = '10000000-0000-4000-8000-000000000032'),
  1::bigint, 'Another account stays'
);
select is(
  (select count(*) from public.items where user_id = '10000000-0000-4000-8000-000000000032')
    + (select count(*) from public.user_settings where user_id = '10000000-0000-4000-8000-000000000032'),
  2::bigint, 'Its notes and settings stay'
);

select * from finish();
rollback;
